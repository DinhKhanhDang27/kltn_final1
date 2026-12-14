// =============================================================================
// sha256_cluster_ingress.sv — Nhận message (AXIS hoặc CPU), chia đoạn, phân lane theo vòng tròn
//
// Tham chiếu: doc/SPEC.md (BLK-SHA256CL-001), D27, D32, D37, D39, D40, D41.
//
// Mỗi cycle xử lý một beat của nguồn đã chọn. Mọi message/đoạn được giao cho lane `lane_q`; sau khi
// đóng một message hoặc một đoạn thì `lane_q` tăng 1 (vòng tròn 0..NumCores-1), khớp với con trỏ
// của sha256_cluster_collect (REQ-FUNC-003, REQ-FUNC-004).
//
// Job được đẩy vào hàng đợi job của lane ở ĐẦU message/đoạn (cùng cycle với word đầu); độ dài đi
// cùng dữ liệu trong word cuối (in_word_t, D41), nên FIFO vào đầy cũng không treo (message FILE lớn).
//
// FSM:
//   StIdle  — ranh giới message: chọn nguồn (src_sel_i), kiểm hợp lệ, hoặc thực hiện lệnh key đang chờ
//   StData  — đang nhận message/đoạn; chunk_start_q = 1 ở beat đầu của đoạn kế tiếp (đẩy job mới)
//   StDrain — nuốt phần còn lại của message lỗi tới tlast (không ghi vào lane)
//   StKey   — phát 2 job khóa: 16 word (key xor 0x36..) tới lane_q rồi 16 word (key xor 0x5c..)
//             tới lane_q+1 (chế độ RAW của engine, D39); key không ra khỏi phần cứng
//
// Hoãn lệnh key (D41): khi keyring có lệnh chờ, ingress ngừng nhận message mới tới khi không còn
// message HMAC đang xử lý (hmac_inflight_q = 0), rồi mới thực hiện lệnh.
// =============================================================================
module sha256_cluster_ingress
  import sha256_cluster_pkg::*;
#(
    parameter int unsigned NumCores = 4
) (
    input logic clk_i,
    input logic rst_ni,

    // Điều khiển (từ thanh ghi)
    input logic en_i,
    input logic src_sel_i,  // 0 = AXIS, 1 = CPU; chỉ có hiệu lực ở ranh giới message
    input logic soft_rst_i, // xung: hủy message đang nhận

    // AXI4-Stream vào
    input  logic             msg_tvalid_i,
    output logic             msg_tready_o,
    input  logic      [31:0] msg_tdata_i,
    input  logic      [ 3:0] msg_tkeep_i,
    input  logic             msg_tlast_i,
    input  msg_user_t        msg_tuser_i,

    // FIFO đường CPU (đọc FWFT)
    input  logic      cpu_valid_i,
    output logic      cpu_ready_o,
    input  cpu_beat_t cpu_beat_i,

    // Tới các lane: word và job dùng chung một bus, valid được giải mã theo lane_q
    output logic     [NumCores-1:0] lane_in_valid_o,
    input  logic     [NumCores-1:0] lane_in_ready_i,
    output in_word_t                lane_in_word_o,
    output logic     [NumCores-1:0] lane_job_valid_o,
    input  logic     [NumCores-1:0] lane_job_ready_i,
    output job_t                    lane_job_o,

    // Keyring
    input  logic [NumKeySlots-1:0] key_valid_i,
    input  logic                   key_cmd_pend_i,     // có lệnh load/clear chờ
    input  logic                   key_cmd_is_load_i,
    input  logic [            1:0] key_cmd_slot_i,
    output logic                   key_load_start_o,   // xung: bắt đầu phát job khóa
    output logic                   key_clear_exec_o,   // xung: thực hiện clear
    output logic [            3:0] key_rd_idx_o,
    input  logic [           31:0] key_rd_word_i,

    // Số message HMAC đang xử lý: collect báo khi lấy kết quả của message HMAC
    input logic hmac_done_i,

    // Cờ lỗi (xung, thứ tự theo chỉ số ErrProto, ErrKeySlot, ErrCpuFull, ErrMode)
    output logic [NumErrFlags-1:0] err_set_o
);

  localparam int unsigned LaneW  = (NumCores > 1) ? $clog2(NumCores) : 1;
  localparam int unsigned ChunkW = $clog2(ChunkWords);

  typedef enum logic [2:0] {
    StIdle,
    StData,
    StDrain,
    StKey
  } ing_state_e;

  ing_state_e st_d;
  ing_state_e st_q;
  logic src_d;
  logic src_q;  // nguồn của message đang nhận (1 = CPU)
  msg_user_t user_d;
  msg_user_t user_q;  // siêu dữ liệu của message đang nhận
  logic [LaneW-1:0] lane_d;
  logic [LaneW-1:0] lane_q;
  logic [ChunkW-1:0] cnt_d;
  logic [ChunkW-1:0] cnt_q;  // số word đã ghi vào đoạn hiện tại
  logic [15:0] chunk_d;
  logic [15:0] chunk_q;
  logic chunk_start_d;
  logic chunk_start_q;  // beat kế là beat đầu của một đoạn (đoạn ≥ 1)
  logic phase_d;
  logic phase_q;  // StKey: 0 = ipad, 1 = opad
  logic [3:0] kcnt_d;
  logic [3:0] kcnt_q;
  logic [1:0] kslot_d;
  logic [1:0] kslot_q;
  logic [7:0] inflight_d;
  logic [7:0] inflight_q;  // số job HMAC đã nhận mà collect chưa lấy kết quả

  // ---------------------------------------------------------------------------
  // Chọn nguồn và chuẩn hóa beat
  // ---------------------------------------------------------------------------
  logic sel_cpu;
  assign sel_cpu = (st_q == StIdle) ? src_sel_i : src_q;

  logic             b_valid;
  logic      [31:0] b_data;
  logic      [ 3:0] b_keep;
  logic             b_last;
  msg_user_t        b_user;
  logic             b_sof_ok;  // CPU: sof = 1 ở beat đầu; AXIS: luôn đúng
  logic             b_cpu_bad;  // CPU: last_keep > 4

  always_comb begin
    if (sel_cpu) begin
      b_valid   = cpu_valid_i;
      b_data    = cpu_beat_i.data;
      b_last    = cpu_beat_i.last;
      b_user    = cpu_beat_i.user;
      b_sof_ok  = cpu_beat_i.sof;
      b_cpu_bad = cpu_beat_i.keep_bad;
      b_keep    = 4'b1111;
      if (cpu_beat_i.last) begin
        unique case (cpu_beat_i.keep_cnt)
          3'd0:    b_keep = 4'b0000;
          3'd1:    b_keep = 4'b1000;
          3'd2:    b_keep = 4'b1100;
          3'd3:    b_keep = 4'b1110;
          default: b_keep = 4'b1111;
        endcase
      end
    end else begin
      b_valid   = msg_tvalid_i;
      b_data    = msg_tdata_i;
      b_last    = msg_tlast_i;
      b_user    = msg_tuser_i;
      b_sof_ok  = 1'b1;
      b_cpu_bad = 1'b0;
      b_keep    = msg_tkeep_i;
    end
  end

  // tkeep hợp lệ (quy ước AXIS, REQ-IF-001) và số byte của word cuối
  logic       keep_ok;
  logic [2:0] keep_bytes;
  always_comb begin
    keep_bytes = 3'd4;
    keep_ok    = 1'b1;
    if (b_last) begin
      unique case (b_keep)
        4'b0000: keep_bytes = 3'd0;
        4'b1000: keep_bytes = 3'd1;
        4'b1100: keep_bytes = 3'd2;
        4'b1110: keep_bytes = 3'd3;
        4'b1111: keep_bytes = 3'd4;
        default: keep_ok = 1'b0;
      endcase
    end else begin
      keep_ok = (b_keep == 4'b1111);
    end
    if (b_cpu_bad) keep_ok = 1'b0;
  end

  // ---------------------------------------------------------------------------
  // Kiểm hợp lệ ở beat đầu
  // ---------------------------------------------------------------------------
  logic bad_mode, bad_slot;
  always_comb begin
    bad_mode = (b_user.mode == msg_mode_e'(2'd3)) || (b_user.hmac && (b_user.mode != ModeFile));
    bad_slot = b_user.hmac && (b_user.mode == ModeFile) && !key_valid_i[b_user.keyslot];
  end

  // ---------------------------------------------------------------------------
  // FSM (một process tổ hợp, một process tuần tự)
  // ---------------------------------------------------------------------------
  logic                 b_ready;  // ingress sẵn sàng nhận beat của nguồn đã chọn
  logic                 take;
  logic                 push_word;
  logic                 push_job;
  in_word_t             word;
  job_t                 job;
  logic                 lane_adv;  // sự kiện: đóng message/đoạn, sang lane kế tiếp
  logic                 close_msg;  // sự kiện: kết thúc message (xóa bộ đếm đoạn)
  logic                 idle_drop;  // StIdle: beat CPU thiếu sof
  logic                 idle_err;  // StIdle: message lỗi biết từ đầu (job JobErr)
  logic                 idle_ok;  // StIdle: message hợp lệ, beat này là beat đầu
  logic                 data_beat;  // beat này được ghi vào FIFO vào của lane_q
  logic                 video;
  logic                 room_in;
  logic                 room_job;
  logic     [LaneW-1:0] lane_inc;  // lane kế tiếp của vòng tròn

  assign room_in  = lane_in_ready_i[lane_q];
  assign room_job = lane_job_ready_i[lane_q];
  assign take     = b_valid && b_ready;

  always_comb begin
    if (lane_q == LaneW'(NumCores - 1)) lane_inc = '0;
    else lane_inc = lane_q + LaneW'(1);
  end

  assign idle_drop = (st_q == StIdle) && take && sel_cpu && !b_sof_ok;
  assign idle_err = (st_q == StIdle) && take && !idle_drop && (bad_mode || bad_slot);
  assign idle_ok = (st_q == StIdle) && take && !idle_drop && !idle_err;
  assign data_beat = idle_ok || ((st_q == StData) && take);
  assign video = ((st_q == StIdle) ? b_user.mode : user_q.mode) != ModeFile;

  always_comb begin
    st_d             = st_q;
    src_d            = src_q;
    user_d           = user_q;
    lane_d           = lane_q;
    cnt_d            = cnt_q;
    chunk_d          = chunk_q;
    chunk_start_d    = chunk_start_q;
    phase_d          = phase_q;
    kcnt_d           = kcnt_q;
    kslot_d          = kslot_q;
    b_ready          = 1'b0;
    push_word        = 1'b0;
    push_job         = 1'b0;
    word             = '0;
    job              = '0;
    lane_adv         = 1'b0;
    close_msg        = 1'b0;
    err_set_o        = '0;
    key_load_start_o = 1'b0;
    key_clear_exec_o = 1'b0;

    case (st_q)
      // -----------------------------------------------------------------------
      StIdle: begin
        if (key_cmd_pend_i) begin
          // Hoãn lệnh key tới khi không còn HMAC đang chạy (D41)
          if (inflight_q == 8'd0) begin
            if (key_cmd_is_load_i) begin
              st_d             = StKey;
              phase_d          = 1'b0;
              kcnt_d           = 4'd0;
              kslot_d          = key_cmd_slot_i;
              key_load_start_o = 1'b1;
            end else begin
              key_clear_exec_o = 1'b1;
            end
          end
        end else begin
          b_ready = en_i && room_in && room_job;
        end
        if (idle_drop) begin
          err_set_o[ErrProto] = 1'b1;  // CPU: beat đầu phải có sof; bỏ beat sai
        end
        if (idle_err) begin
          // Lỗi biết từ đầu: job lỗi, nuốt phần còn lại của message
          err_set_o[bad_mode ? ErrMode : ErrKeySlot] = 1'b1;
          push_job = 1'b1;
          job.kind = JobErr;
          job.user = b_user;
          lane_adv = 1'b1;
          if (!b_last) begin
            st_d  = StDrain;
            src_d = sel_cpu;
          end
        end
        if (idle_ok) begin
          push_job      = 1'b1;
          job.kind      = JobMsg;
          job.user      = b_user;
          job.chunk_idx = 16'd0;
          src_d         = sel_cpu;
          user_d        = b_user;
          st_d          = StData;
        end
      end
      // -----------------------------------------------------------------------
      StData: begin
        b_ready = en_i && room_in && (!chunk_start_q || room_job);
        if (take && chunk_start_q) begin
          push_job      = 1'b1;
          job.kind      = JobMsg;
          job.user      = user_q;
          job.chunk_idx = chunk_q;
          chunk_start_d = 1'b0;
        end
      end
      // -----------------------------------------------------------------------
      StDrain: begin
        b_ready = en_i;
        if (take && b_last) st_d = StIdle;
      end
      // -----------------------------------------------------------------------
      StKey: begin
        // 16 word key xor pad tới lane_q (ipad), rồi 16 word tới lane_q + 1 (opad); word đầu kèm job
        push_word = room_in && (kcnt_q != 4'd0 || room_job);
        word.data = key_rd_word_i ^ (phase_q ? 32'h5c5c_5c5c : 32'h3636_3636);
        word.last = (kcnt_q == 4'd15);
        word.info = word.last ? 3'd4 : 3'd0;
        if (push_word) begin
          if (kcnt_q == 4'd0) begin
            push_job = 1'b1;
            if (phase_q) job.kind = JobKeyOpad;
            else job.kind = JobKeyIpad;
            job.user.keyslot = kslot_q;
          end
          kcnt_d = kcnt_q + 4'd1;
          if (word.last) begin
            lane_adv = 1'b1;
            phase_d  = 1'b1;
            if (phase_q) st_d = StIdle;
          end
        end
      end
      default: st_d = StIdle;
    endcase

    // Ghi word dữ liệu của message (beat đầu ở StIdle hoặc beat bất kỳ ở StData)
    if (data_beat) begin
      push_word = 1'b1;
      word.data = b_data;
      if (!keep_ok) begin
        // Beat vi phạm tkeep: word cuối đánh dấu lỗi, phần còn lại của message bị nuốt
        err_set_o[ErrProto] = 1'b1;
        word.last           = 1'b1;
        word.info           = InfoKeepErr;
        lane_adv            = 1'b1;
        close_msg           = 1'b1;
        if (b_last) begin
          st_d = StIdle;
        end else begin
          st_d  = StDrain;
          src_d = sel_cpu;
        end
      end else if (b_last) begin
        word.last = 1'b1;
        word.info = keep_bytes;
        lane_adv  = 1'b1;
        close_msg = 1'b1;
        st_d      = StIdle;
      end else if (video && cnt_q == ChunkW'(ChunkWords - 1)) begin
        // Word thứ 1024 của đoạn mà message còn tiếp: đóng đoạn, đoạn sau sang lane kế
        word.last     = 1'b1;
        word.info     = InfoChunkEnd;
        lane_adv      = 1'b1;
        cnt_d         = '0;
        chunk_d       = chunk_q + 16'd1;
        chunk_start_d = 1'b1;
      end else begin
        cnt_d = cnt_q + ChunkW'(1);
      end
    end

    if (close_msg) begin
      cnt_d         = '0;
      chunk_d       = 16'd0;
      chunk_start_d = 1'b0;
    end
    if (lane_adv) lane_d = lane_inc;

    // Hủy mềm: message AXIS đang dở thì nuốt nốt tới tlast, các trường hợp khác về StIdle
    if (soft_rst_i) begin
      if ((st_q == StData || st_q == StDrain) && !src_q) st_d = StDrain;
      else st_d = StIdle;
      lane_d        = '0;
      cnt_d         = '0;
      chunk_d       = 16'd0;
      chunk_start_d = 1'b0;
      phase_d       = 1'b0;
      kcnt_d        = 4'd0;
    end
  end

  assign lane_in_word_o = word;
  assign lane_job_o     = job;
  assign key_rd_idx_o   = kcnt_q;

  always_comb begin
    lane_in_valid_o  = '0;
    lane_job_valid_o = '0;
    if (push_word) lane_in_valid_o[lane_q] = 1'b1;
    if (push_job) lane_job_valid_o[lane_q] = 1'b1;
  end

  // Nguồn nhận được bắt tay
  assign msg_tready_o = b_ready && !sel_cpu;
  assign cpu_ready_o  = b_ready && sel_cpu;

  // Bộ đếm job HMAC đang chạy
  logic inflight_inc;
  assign inflight_inc = push_job && job.user.hmac && (job.kind == JobMsg || job.kind == JobErr);
  always_comb begin
    inflight_d = inflight_q;
    if (inflight_inc && !hmac_done_i) inflight_d = inflight_q + 8'd1;
    else if (!inflight_inc && hmac_done_i) inflight_d = inflight_q - 8'd1;
    if (soft_rst_i) inflight_d = 8'd0;
  end

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      st_q          <= StIdle;
      src_q         <= 1'b0;
      user_q        <= '0;
      lane_q        <= '0;
      cnt_q         <= '0;
      chunk_q       <= 16'd0;
      chunk_start_q <= 1'b0;
      phase_q       <= 1'b0;
      kcnt_q        <= 4'd0;
      kslot_q       <= 2'd0;
      inflight_q    <= 8'd0;
    end else begin
      st_q          <= st_d;
      src_q         <= src_d;
      user_q        <= user_d;
      lane_q        <= lane_d;
      cnt_q         <= cnt_d;
      chunk_q       <= chunk_d;
      chunk_start_q <= chunk_start_d;
      phase_q       <= phase_d;
      kcnt_q        <= kcnt_d;
      kslot_q       <= kslot_d;
      inflight_q    <= inflight_d;
    end
  end

  if (NumCores < 1 || NumCores > MaxCores) begin : g_bad_cores
    $error("sha256_cluster_ingress: NumCores must be in 1..MaxCores");
  end

endmodule
