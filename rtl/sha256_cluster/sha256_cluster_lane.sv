// =============================================================================
// sha256_cluster_lane.sv — Một lane: FIFO vào + hàng đợi job + sha256_engine + FSM
//
// Tham chiếu: sha256_cluster_spec.md (BLK-SHA256CL-001), D32, D34, D39, D40, D41; BLK-SHA256-001 (engine).
//
// Lane lấy một job rồi xử lý tới khi trả đúng một kết quả cho collect (INV-004):
//   JobMsg FILE  : word FIFO vào → engine (InitIv, hoặc InitLoad + ipad khi HMAC)
//   JobMsg VIDEO : header 8 byte "SVPL" || chunk_idx (D32) chèn ở đầu, rồi word FIFO vào
//   HMAC         : sau bước trong, 8 word digest trong → engine (InitLoad + opad), tự động (D34)
//   JobKey*      : 16 word từ FIFO vào, engine ở chế độ RAW (D39): kết quả là trạng thái ipad/opad
//   JobErr       : không có dữ liệu, kết quả err = 1, digest 0
//
// Độ dài đi cùng dữ liệu (in_word_t, D41); lane tự đếm byte để tính len_bytes và số block (PERF_BLOCKS):
//   block = floor((L + 8) / 64) + 1 với L = số byte đưa vào engine (VIDEO: dữ liệu + 8 byte header),
//   job khóa 1 block, bước ngoài HMAC +1 block, JobErr 0 block.
//
// Reset mềm: engine không có cổng hủy nên được reset bằng rst_ni && !soft_rst_i (soft_rst_i là đầu ra
// flop của khối thanh ghi, không có glitch); FIFO xóa bằng clr_i.
// =============================================================================
module sha256_cluster_lane
  import sha256_cluster_pkg::*;
  import sha256_pkg::init_e;
  import sha256_pkg::InitIv;
  import sha256_pkg::InitLoad;
#(
    parameter int unsigned InFifoDepth = 1024,
    parameter bit DoubleBuf = 1'b1
) (
    input logic clk_i,
    input logic rst_ni,
    input logic soft_rst_i,

    // Từ ingress
    input  logic     in_valid_i,
    output logic     in_ready_o,
    input  in_word_t in_word_i,
    input  logic     job_valid_i,
    output logic     job_ready_o,
    input  job_t     job_i,

    // Trạng thái chuỗi ipad/opad đã tính sẵn của các keyslot (từ keyring)
    input logic [NumKeySlots-1:0][255:0] ipad_state_i,
    input logic [NumKeySlots-1:0][255:0] opad_state_i,

    // Kết quả tới collect
    output logic      res_valid_o,
    input  logic      res_ready_i,
    output lane_res_t res_o,

    output logic busy_o
);

  localparam int unsigned InDepthW = $clog2(InFifoDepth) + 1;

  // ---------------------------------------------------------------------------
  // FIFO vào và hàng đợi job
  // ---------------------------------------------------------------------------
  logic                    f_valid;
  logic                    f_ready;
  in_word_t                f_word;
  logic     [InDepthW-1:0] in_depth;

  prim_fifo_sync #(
      .Width($bits(in_word_t)),
      .Depth(InFifoDepth)
  ) u_in_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (soft_rst_i),
      .wvalid_i(in_valid_i),
      .wready_o(in_ready_o),
      .wdata_i (in_word_i),
      .rvalid_o(f_valid),
      .rready_i(f_ready),
      .rdata_o (f_word),
      .depth_o (in_depth)
  );

  logic       jq_valid;
  logic       jq_ready;
  job_t       jq_job;
  logic [2:0] jq_depth;

  prim_fifo_sync #(
      .Width($bits(job_t)),
      .Depth(4)
  ) u_job_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (soft_rst_i),
      .wvalid_i(job_valid_i),
      .wready_o(job_ready_o),
      .wdata_i (job_i),
      .rvalid_o(jq_valid),
      .rready_i(jq_ready),
      .rdata_o (jq_job),
      .depth_o (jq_depth)
  );

  // ---------------------------------------------------------------------------
  // Engine
  // ---------------------------------------------------------------------------
  logic          eng_valid;
  logic          eng_ready;
  logic  [ 31:0] eng_data;
  logic  [  3:0] eng_keep;
  logic          eng_last;
  init_e         eng_init;
  logic          eng_nopad;
  logic  [255:0] eng_state;
  logic  [  7:0] eng_len_off;
  logic          eng_res_valid;
  logic          eng_res_ready;
  logic  [255:0] eng_digest;
  logic          eng_rst_n;
  logic          eng_busy;
  logic          eng_proto_err;

  assign eng_rst_n = rst_ni && !soft_rst_i;

  sha256_engine #(
      .DoubleBuf(DoubleBuf)
  ) u_engine (
      .clk_i        (clk_i),
      .rst_ni       (eng_rst_n),
      .msg_tvalid_i (eng_valid),
      .msg_tready_o (eng_ready),
      .msg_tdata_i  (eng_data),
      .msg_tkeep_i  (eng_keep),
      .msg_tlast_i  (eng_last),
      .msg_init_i   (eng_init),
      .msg_nopad_i  (eng_nopad),
      .msg_state_i  (eng_state),
      .msg_len_off_i(eng_len_off),
      .res_valid_o  (eng_res_valid),
      .res_ready_i  (eng_res_ready),
      .res_digest_o (eng_digest),
      .busy_o       (eng_busy),
      .proto_err_o  (eng_proto_err)
  );

  // ---------------------------------------------------------------------------
  // FSM
  // ---------------------------------------------------------------------------
  typedef enum logic [3:0] {
    StIdle,
    StHdr0,     // gửi LeafMagic
    StHdr1,     // gửi chunk_idx (kèm tlast nếu đoạn rỗng)
    StBody,     // word dữ liệu từ FIFO vào
    StWaitIn,   // chờ kết quả bước trong (hoặc message thường)
    StOuter,    // 8 word digest bước trong
    StWaitOut,  // chờ kết quả bước ngoài
    StResult    // giữ kết quả cho collect
  } lane_state_e;

  lane_state_e         st_d;
  lane_state_e         st_q;
  job_t                job_d;
  job_t                job_q;
  logic        [255:0] digest_d;
  logic        [255:0] digest_q;
  logic                err_d;
  logic                err_q;
  logic                last_chunk_d;
  logic                last_chunk_q;
  logic        [ 31:0] bytes_d;
  logic        [ 31:0] bytes_q;  // byte dữ liệu của job (không tính header SVPL)
  logic        [  2:0] ocnt_d;
  logic        [  2:0] ocnt_q;  // word đã gửi của bước ngoài HMAC

  logic                is_key;
  logic                is_hmac;
  logic                is_video;
  assign is_key   = (job_q.kind == JobKeyIpad) || (job_q.kind == JobKeyOpad);
  assign is_hmac  = (job_q.kind == JobMsg) && job_q.user.hmac;
  assign is_video = (job_q.kind == JobMsg) && (job_q.user.mode != ModeFile);

  // Word của FIFO vào → tkeep/tlast và số byte đếm vào len_bytes
  logic [3:0] f_keep;
  logic [2:0] f_bytes;
  logic       f_empty_msg;  // word cuối của message rỗng (0 byte)
  always_comb begin
    f_keep  = 4'b1111;
    f_bytes = 3'd4;
    if (f_word.last) begin
      unique case (f_word.info)
        3'd0: begin
          f_keep  = 4'b0000;
          f_bytes = 3'd0;
        end
        3'd1: begin
          f_keep  = 4'b1000;
          f_bytes = 3'd1;
        end
        3'd2: begin
          f_keep  = 4'b1100;
          f_bytes = 3'd2;
        end
        3'd3: begin
          f_keep  = 4'b1110;
          f_bytes = 3'd3;
        end
        InfoKeepErr: begin
          f_keep  = 4'b1111;
          f_bytes = 3'd0;
        end
        default: begin  // 4 và InfoChunkEnd: đủ 4 byte
          f_keep  = 4'b1111;
          f_bytes = 3'd4;
        end
      endcase
    end
  end
  assign f_empty_msg = f_word.last && (f_word.info == 3'd0);

  // Số block của job
  logic [31:0] blocks_calc;
  always_comb begin
    unique case (job_q.kind)
      JobErr:  blocks_calc = 32'd0;
      JobMsg: begin
        blocks_calc = ((bytes_q + (is_video ? 32'd16 : 32'd8)) >> 6) + 32'd1;
        if (is_hmac && !err_q) blocks_calc = blocks_calc + 32'd1;
      end
      default: blocks_calc = 32'd1;  // job khóa (RAW)
    endcase
  end

  always_comb begin
    st_d          = st_q;
    job_d         = job_q;
    digest_d      = digest_q;
    err_d         = err_q;
    last_chunk_d  = last_chunk_q;
    bytes_d       = bytes_q;
    ocnt_d        = ocnt_q;
    jq_ready      = 1'b0;
    f_ready       = 1'b0;
    eng_valid     = 1'b0;
    eng_data      = f_word.data;
    eng_keep      = f_keep;
    eng_last      = f_word.last;
    eng_nopad     = is_key;
    eng_init      = InitIv;
    eng_state     = '0;
    eng_len_off   = 8'd0;
    eng_res_ready = 1'b0;
    res_valid_o   = 1'b0;

    // Chế độ engine: HMAC nạp trạng thái ipad (bước trong) hoặc opad (bước ngoài) với len_off = 64
    if (is_hmac) begin
      eng_init = InitLoad;
      eng_state   = (st_q == StOuter || st_q == StWaitOut) ? opad_state_i[job_q.user.keyslot]
                                                           : ipad_state_i[job_q.user.keyslot];
      eng_len_off = 8'd64;
    end

    unique case (st_q)
      StIdle: begin
        jq_ready = jq_valid;
        if (jq_valid) begin
          job_d        = jq_job;
          bytes_d      = 32'd0;
          err_d        = 1'b0;
          last_chunk_d = 1'b1;
          if (jq_job.kind == JobErr) begin
            err_d = 1'b1;
            st_d  = StResult;
          end else if (jq_job.kind == JobMsg && jq_job.user.mode != ModeFile) begin
            st_d = StHdr0;
          end else begin
            st_d = StBody;
          end
        end
      end

      StHdr0: begin
        eng_valid = 1'b1;
        eng_data  = LeafMagic;
        eng_keep  = 4'b1111;
        eng_last  = 1'b0;
        if (eng_ready) st_d = StHdr1;
      end

      StHdr1: begin
        // Cần word đầu của đoạn để biết đoạn có rỗng không (message VIDEO rỗng)
        eng_valid = f_valid;
        eng_data  = {16'd0, job_q.chunk_idx};
        eng_keep  = 4'b1111;
        eng_last  = f_empty_msg;
        if (f_valid && eng_ready) begin
          if (f_empty_msg) begin
            f_ready = 1'b1;  // bỏ word kết thúc rỗng
            st_d    = StWaitIn;
          end else begin
            st_d = StBody;
          end
        end
      end

      StBody: begin
        eng_valid = f_valid;
        if (f_valid && eng_ready) begin
          f_ready = 1'b1;
          bytes_d = bytes_q + 32'(f_bytes);
          if (f_word.last) begin
            last_chunk_d = (f_word.info != InfoChunkEnd);
            if (f_word.info == InfoKeepErr) err_d = 1'b1;
            st_d = StWaitIn;
          end
        end
      end

      StWaitIn: begin
        eng_res_ready = 1'b1;
        if (eng_res_valid) begin
          digest_d = eng_digest;
          if (is_hmac && !err_q) begin
            ocnt_d = 3'd0;
            st_d   = StOuter;
          end else begin
            st_d = StResult;
          end
        end
      end

      StOuter: begin
        // 8 word digest bước trong, H0 trước (byte đầu ở [31:24])
        eng_valid = 1'b1;
        eng_data  = digest_q[255-:32];
        eng_keep  = 4'b1111;
        eng_last  = (ocnt_q == 3'd7);
        if (eng_ready) begin
          digest_d = {digest_q[223:0], 32'd0};
          ocnt_d   = ocnt_q + 3'd1;
          if (ocnt_q == 3'd7) st_d = StWaitOut;
        end
      end

      StWaitOut: begin
        eng_res_ready = 1'b1;
        if (eng_res_valid) begin
          digest_d = eng_digest;
          st_d     = StResult;
        end
      end

      StResult: begin
        res_valid_o = 1'b1;
        if (res_ready_i) st_d = StIdle;
      end

      default: st_d = StIdle;
    endcase

    // Ingress đã kiểm tkeep nên engine không bao giờ thấy beat sai; nếu có thì kết quả là lỗi
    if (eng_proto_err) err_d = 1'b1;

    if (soft_rst_i) st_d = StIdle;
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      st_q         <= StIdle;
      job_q        <= '0;
      digest_q     <= '0;
      err_q        <= 1'b0;
      last_chunk_q <= 1'b1;
      bytes_q      <= 32'd0;
      ocnt_q       <= 3'd0;
    end else begin
      st_q         <= st_d;
      job_q        <= job_d;
      digest_q     <= digest_d;
      err_q        <= err_d;
      last_chunk_q <= last_chunk_d;
      bytes_q      <= bytes_d;
      ocnt_q       <= ocnt_d;
    end
  end

  // Kết quả
  always_comb begin
    res_o                  = '0;
    res_o.kind             = job_q.kind;
    res_o.slot             = job_q.user.keyslot;
    res_o.blocks           = blocks_calc;
    res_o.entry.frame_id   = job_q.user.frame_id;
    res_o.entry.stream_id  = job_q.user.stream_id;
    res_o.entry.mode       = job_q.user.mode;
    res_o.entry.hmac       = job_q.user.hmac;
    res_o.entry.err        = err_q;
    res_o.entry.chunk_idx  = job_q.chunk_idx;
    res_o.entry.last_chunk = last_chunk_q;
    res_o.entry.len_bytes  = bytes_q;
    res_o.entry.digest     = err_q ? 256'd0 : digest_q;
  end

  assign busy_o = (st_q != StIdle) || (jq_depth != 3'd0) || (in_depth != '0) || eng_busy;

endmodule
