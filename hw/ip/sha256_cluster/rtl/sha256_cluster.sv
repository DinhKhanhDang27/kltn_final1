// =============================================================================
// sha256_cluster.sv — Cụm SHA-256: ingress, NumCores lane, keyring, collect, thanh ghi APB
//
// Tham chiếu: doc/SPEC.md (BLK-SHA256CL-001), D27, D32, D34, D35, D37, D39, D40, D41.
//
// Nguồn message: AXI4-Stream (msg_*, đường MAC/DMA) hoặc CPU (CPU_DATA); chọn bằng CTRL.src_sel,
// chỉ đổi ở ranh giới message. Ingress chia frame VIDEO thành đoạn 4 KB, giao message/đoạn cho các lane
// theo vòng tròn; collect thu kết quả theo cùng vòng tròn nên FIFO kết quả luôn đúng thứ tự.
// Thanh ghi APB do reggen sinh (sha256_cluster_reg_top); top nối thanh ghi với các khối và đếm PERF_*.
// =============================================================================
module sha256_cluster
  import sha256_cluster_pkg::*;
  import sha256_cluster_reg_pkg::*;
#(
    parameter int unsigned NumCores = 4,
    parameter int unsigned InFifoDepth = 1024,
    parameter int unsigned ResFifoDepth = 16,
    parameter int unsigned CpuFifoDepth = 16,
    parameter bit DoubleBuf = 1'b1
) (
    input logic clk_i,
    input logic rst_ni,

    // Message vào (AXI4-Stream, tuser lấy ở beat đầu)
    input  logic             msg_tvalid_i,
    output logic             msg_tready_o,
    input  logic      [31:0] msg_tdata_i,
    input  logic      [ 3:0] msg_tkeep_i,
    input  logic             msg_tlast_i,
    input  msg_user_t        msg_tuser_i,

    // Thanh ghi APB4
    input  apb_pkg::apb_req_t apb_req_i,
    output apb_pkg::apb_rsp_t apb_rsp_o,

    // Ngắt mức
    output logic irq_o
);

  if (NumCores < 1 || NumCores > MaxCores) begin : g_bad_cores
    $error("sha256_cluster: NumCores must be in 1..MaxCores");
  end
  if (InFifoDepth < 2 || (InFifoDepth & (InFifoDepth - 1)) != 0) begin : g_bad_in_depth
    $error("sha256_cluster: InFifoDepth must be a power of 2 and >= 2");
  end
  if (ResFifoDepth < 2 || (ResFifoDepth & (ResFifoDepth - 1)) != 0) begin : g_bad_res_depth
    $error("sha256_cluster: ResFifoDepth must be a power of 2 and >= 2");
  end
  if (CpuFifoDepth < 2 || (CpuFifoDepth & (CpuFifoDepth - 1)) != 0) begin : g_bad_cpu_depth
    $error("sha256_cluster: CpuFifoDepth must be a power of 2 and >= 2");
  end

  sha256_cluster_reg2hw_t reg2hw;
  sha256_cluster_hw2reg_t hw2reg;

  // Tín hiệu nối giữa các lane (tạo trong generate) và collect/ingress
  logic [NumCores-1:0] lane_in_ready;
  logic [NumCores-1:0] lane_job_ready;
  logic [NumCores-1:0] lane_res_valid;
  lane_res_t [NumCores-1:0] lane_res;
  logic [NumCores-1:0] lane_busy;
  logic [NumKeySlots-1:0][255:0] ipad_state;
  logic [NumKeySlots-1:0][255:0] opad_state;

  /*AUTOLOGIC*/
  // Beginning of automatic wires (for undeclared instantiated-module outputs)
  logic [31:0] blocks_add;  // From u_collect of sha256_cluster_collect.v
  logic cpu_ready;  // From u_ingress of sha256_cluster_ingress.v
  logic [NumErrFlags-1:0] err_set;  // From u_ingress of sha256_cluster_ingress.v
  res_entry_t head;  // From u_collect of sha256_cluster_collect.v
  logic head_valid;  // From u_collect of sha256_cluster_collect.v
  logic hmac_done;  // From u_collect of sha256_cluster_collect.v
  logic key_busy;  // From u_keyring of sha256_cluster_keyring.v
  logic key_clear_exec;  // From u_ingress of sha256_cluster_ingress.v
  logic key_cmd_is_load;  // From u_keyring of sha256_cluster_keyring.v
  logic key_cmd_pend;  // From u_keyring of sha256_cluster_keyring.v
  logic [1:0] key_cmd_slot;  // From u_keyring of sha256_cluster_keyring.v
  logic key_err_set;  // From u_keyring of sha256_cluster_keyring.v
  logic key_load_start;  // From u_ingress of sha256_cluster_ingress.v
  logic [3:0] key_rd_idx;  // From u_ingress of sha256_cluster_ingress.v
  logic [31:0] key_rd_word;  // From u_keyring of sha256_cluster_keyring.v
  logic [255:0] key_res_digest;  // From u_collect of sha256_cluster_collect.v
  job_kind_e key_res_kind;  // From u_collect of sha256_cluster_collect.v
  logic [1:0] key_res_slot;  // From u_collect of sha256_cluster_collect.v
  logic key_res_valid;  // From u_collect of sha256_cluster_collect.v
  logic [NumKeySlots-1:0] key_valid;  // From u_keyring of sha256_cluster_keyring.v
  logic [NumCores-1:0] lane_in_valid;  // From u_ingress of sha256_cluster_ingress.v
  in_word_t lane_in_word;  // From u_ingress of sha256_cluster_ingress.v
  job_t lane_job;  // From u_ingress of sha256_cluster_ingress.v
  logic [NumCores-1:0] lane_job_valid;  // From u_ingress of sha256_cluster_ingress.v
  logic [NumCores-1:0] lane_res_ready;  // From u_collect of sha256_cluster_collect.v
  logic res_avail;  // From u_collect of sha256_cluster_collect.v
  logic res_empty;  // From u_collect of sha256_cluster_collect.v
  logic res_full;  // From u_collect of sha256_cluster_collect.v
  res_entry_t snap;  // From u_collect of sha256_cluster_collect.v
  // End of automatics

  // Tín hiệu điều khiển lấy từ thanh ghi
  logic en, src_sel, soft_rst;
  logic [ 1:0] key_sel;
  logic [ 6:0] key_len;
  logic [31:0] key_data;
  logic key_data_qe, key_load, key_clear;
  logic res_pop;
  assign en          = reg2hw.ctrl_en;
  assign src_sel     = reg2hw.ctrl_src_sel;
  assign soft_rst    = reg2hw.ctrl_soft_rst;
  assign key_sel     = reg2hw.key_sel_slot;
  assign key_len     = reg2hw.key_len_len;
  assign key_data    = reg2hw.key_data_word;
  assign key_data_qe = reg2hw.key_data_word_qe;
  assign key_load    = reg2hw.key_cmd_load;
  assign key_clear   = reg2hw.key_cmd_clear;
  assign res_pop     = reg2hw.res_meta_re;

  // ---------------------------------------------------------------------------
  // Khối thanh ghi (APB4)
  // ---------------------------------------------------------------------------
  /* sha256_cluster_reg_top AUTO_TEMPLATE (
       .clk_i (clk_i),
       .apb_\(.*\) (apb_\1[]),
       .\(.*\)_[io] (\1[]),
     ); */
  sha256_cluster_reg_top u_reg_top (
      /*AUTOINST*/
      // Outputs
      .apb_rsp_o(apb_rsp_o),  // Templated
      .reg2hw_o(reg2hw),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),
      .apb_req_i(apb_req_i),  // Templated
      .hw2reg_i(hw2reg)
  );  // Templated

  // ---------------------------------------------------------------------------
  // Đường CPU: mỗi lần ghi CPU_DATA đẩy word + siêu dữ liệu hiện tại vào FIFO (D41)
  // ---------------------------------------------------------------------------
  cpu_beat_t cpu_wbeat;
  logic cpu_wready;
  logic cpu_wvalid;
  logic [$clog2(CpuFifoDepth):0] cpu_depth;
  logic cpu_full_set;
  logic cpu_valid;
  cpu_beat_t cpu_beat;
  logic [NumErrFlags-1:0] err_pulse;

  always_comb begin
    cpu_wbeat = '0;
    cpu_wbeat.user.frame_id = reg2hw.cpu_msg_id_frame_id;
    cpu_wbeat.user.stream_id = reg2hw.cpu_msg_ctrl_stream_id;
    cpu_wbeat.user.mode = msg_mode_e'(reg2hw.cpu_msg_ctrl_mode);
    cpu_wbeat.user.hmac = reg2hw.cpu_msg_ctrl_hmac;
    cpu_wbeat.user.keyslot = reg2hw.cpu_msg_ctrl_keyslot;
    cpu_wbeat.sof = reg2hw.cpu_msg_ctrl_sof;
    cpu_wbeat.last = reg2hw.cpu_msg_ctrl_last;
    cpu_wbeat.keep_cnt = reg2hw.cpu_msg_ctrl_last_keep[2:0];
    cpu_wbeat.keep_bad = (reg2hw.cpu_msg_ctrl_last_keep > 8'd4);
    cpu_wbeat.data = reg2hw.cpu_data_word;
  end

  assign cpu_wvalid   = reg2hw.cpu_data_word_qe;
  assign cpu_full_set = cpu_wvalid && !cpu_wready;

  prim_fifo_sync #(
      .Width($bits(cpu_beat_t)),
      .Depth(CpuFifoDepth)
  ) u_cpu_fifo (
      .clk_i   (clk_i),
      .rst_ni  (rst_ni),
      .clr_i   (soft_rst),
      .wvalid_i(cpu_wvalid),
      .wready_o(cpu_wready),
      .wdata_i (cpu_wbeat),
      .rvalid_o(cpu_valid),
      .rready_i(cpu_ready),
      .rdata_o (cpu_beat),
      .depth_o (cpu_depth)
  );

  // ---------------------------------------------------------------------------
  // Ingress
  // ---------------------------------------------------------------------------
  /* sha256_cluster_ingress AUTO_TEMPLATE (
       .clk_i (clk_i),
       .msg_\(.*\) (msg_\1[]),
       .\(.*\)_[io] (\1[]),
     ); */
  sha256_cluster_ingress #(
      /*AUTOINSTPARAM*/
      // Parameters
      .NumCores(NumCores)
  ) u_ingress (
      /*AUTOINST*/
      // Outputs
      .msg_tready_o(msg_tready_o),  // Templated
      .cpu_ready_o(cpu_ready),  // Templated
      .lane_in_valid_o(lane_in_valid[NumCores-1:0]),  // Templated
      .lane_in_word_o(lane_in_word),  // Templated
      .lane_job_valid_o(lane_job_valid[NumCores-1:0]),  // Templated
      .lane_job_o(lane_job),  // Templated
      .key_load_start_o(key_load_start),  // Templated
      .key_clear_exec_o(key_clear_exec),  // Templated
      .key_rd_idx_o(key_rd_idx[3:0]),  // Templated
      .err_set_o(err_set[NumErrFlags-1:0]),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),
      .en_i(en),  // Templated
      .src_sel_i(src_sel),  // Templated
      .soft_rst_i(soft_rst),  // Templated
      .msg_tvalid_i(msg_tvalid_i),  // Templated
      .msg_tdata_i(msg_tdata_i[31:0]),  // Templated
      .msg_tkeep_i(msg_tkeep_i[3:0]),  // Templated
      .msg_tlast_i(msg_tlast_i),  // Templated
      .msg_tuser_i(msg_tuser_i),  // Templated
      .cpu_valid_i(cpu_valid),  // Templated
      .cpu_beat_i(cpu_beat),  // Templated
      .lane_in_ready_i(lane_in_ready[NumCores-1:0]),  // Templated
      .lane_job_ready_i(lane_job_ready[NumCores-1:0]),  // Templated
      .key_valid_i(key_valid[NumKeySlots-1:0]),  // Templated
      .key_cmd_pend_i(key_cmd_pend),  // Templated
      .key_cmd_is_load_i(key_cmd_is_load),  // Templated
      .key_cmd_slot_i(key_cmd_slot[1:0]),  // Templated
      .key_rd_word_i(key_rd_word[31:0]),  // Templated
      .hmac_done_i(hmac_done)
  );  // Templated

  // ---------------------------------------------------------------------------
  // Lane
  // ---------------------------------------------------------------------------
  for (genvar i = 0; i < NumCores; i++) begin : g_lane
    sha256_cluster_lane #(
        .InFifoDepth(InFifoDepth),
        .DoubleBuf  (DoubleBuf)
    ) u_lane (
        .clk_i       (clk_i),
        .rst_ni      (rst_ni),
        .soft_rst_i  (soft_rst),
        .in_valid_i  (lane_in_valid[i]),
        .in_ready_o  (lane_in_ready[i]),
        .in_word_i   (lane_in_word),
        .job_valid_i (lane_job_valid[i]),
        .job_ready_o (lane_job_ready[i]),
        .job_i       (lane_job),
        .ipad_state_i(ipad_state),
        .opad_state_i(opad_state),
        .res_valid_o (lane_res_valid[i]),
        .res_ready_i (lane_res_ready[i]),
        .res_o       (lane_res[i]),
        .busy_o      (lane_busy[i])
    );
  end

  // ---------------------------------------------------------------------------
  // Keyring và collect
  // ---------------------------------------------------------------------------
  /* sha256_cluster_keyring AUTO_TEMPLATE (
       .clk_i (clk_i),
       .ipad_state_o (ipad_state),
       .opad_state_o (opad_state),
       .\(.*\)_[io] (\1[]),
     ); */
  sha256_cluster_keyring u_keyring (
      /*AUTOINST*/
      // Outputs
      .key_valid_o(key_valid[NumKeySlots-1:0]),  // Templated
      .key_busy_o(key_busy),  // Templated
      .key_err_set_o(key_err_set),  // Templated
      .key_cmd_pend_o(key_cmd_pend),  // Templated
      .key_cmd_is_load_o(key_cmd_is_load),  // Templated
      .key_cmd_slot_o(key_cmd_slot[1:0]),  // Templated
      .key_rd_word_o(key_rd_word[31:0]),  // Templated
      .ipad_state_o(ipad_state),  // Templated
      .opad_state_o(opad_state),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),
      .soft_rst_i(soft_rst),  // Templated
      .key_sel_i(key_sel[1:0]),  // Templated
      .key_len_i(key_len[6:0]),  // Templated
      .key_data_i(key_data[31:0]),  // Templated
      .key_data_qe_i(key_data_qe),  // Templated
      .key_load_i(key_load),  // Templated
      .key_clear_i(key_clear),  // Templated
      .key_load_start_i(key_load_start),  // Templated
      .key_clear_exec_i(key_clear_exec),  // Templated
      .key_rd_idx_i(key_rd_idx[3:0]),  // Templated
      .key_res_valid_i(key_res_valid),  // Templated
      .key_res_kind_i(key_res_kind),  // Templated
      .key_res_slot_i(key_res_slot[1:0]),  // Templated
      .key_res_digest_i(key_res_digest[255:0])
  );  // Templated

  /* sha256_cluster_collect AUTO_TEMPLATE (
       .clk_i (clk_i),
       .\(.*\)_[io] (\1[]),
     ); */
  sha256_cluster_collect #(
      /*AUTOINSTPARAM*/
      // Parameters
      .NumCores(NumCores),
      .ResFifoDepth(ResFifoDepth)
  ) u_collect (
      /*AUTOINST*/
      // Outputs
      .lane_res_ready_o(lane_res_ready[NumCores-1:0]),  // Templated
      .key_res_valid_o(key_res_valid),  // Templated
      .key_res_kind_o(key_res_kind),  // Templated
      .key_res_slot_o(key_res_slot[1:0]),  // Templated
      .key_res_digest_o(key_res_digest[255:0]),  // Templated
      .blocks_add_o(blocks_add[31:0]),  // Templated
      .hmac_done_o(hmac_done),  // Templated
      .res_empty_o(res_empty),  // Templated
      .res_full_o(res_full),  // Templated
      .res_avail_o(res_avail),  // Templated
      .head_o(head),  // Templated
      .head_valid_o(head_valid),  // Templated
      .snap_o(snap),  // Templated
      // Inputs
      .clk_i(clk_i),  // Templated
      .rst_ni(rst_ni),
      .soft_rst_i(soft_rst),  // Templated
      .lane_res_valid_i(lane_res_valid[NumCores-1:0]),  // Templated
      .lane_res_i(lane_res[NumCores-1:0]),  // Templated
      .res_pop_i(res_pop)
  );  // Templated

  // ---------------------------------------------------------------------------
  // PERF_CYCLES, PERF_BLOCKS
  // ---------------------------------------------------------------------------
  logic [31:0] perf_cycles_q;
  logic [31:0] perf_blocks_q;

  always_ff @(posedge clk_i or negedge rst_ni) begin
    if (!rst_ni) begin
      perf_cycles_q <= 32'd0;
      perf_blocks_q <= 32'd0;
    end else if (soft_rst) begin
      perf_cycles_q <= 32'd0;
      perf_blocks_q <= 32'd0;
    end else begin
      if (|lane_busy) perf_cycles_q <= perf_cycles_q + 32'd1;
      perf_blocks_q <= perf_blocks_q + blocks_add;
    end
  end

  // ---------------------------------------------------------------------------
  // Nối trạng thái phần cứng vào thanh ghi
  // ---------------------------------------------------------------------------
  res_entry_t head_m;  // đầu FIFO, che về 0 khi rỗng (bộ nhớ FIFO chưa khởi tạo cho X)
  assign head_m = head_valid ? head : '0;
  logic [255:0] snap_digest;  // Icarus không nhận part-select trên trường của struct
  assign snap_digest = snap.digest;
  logic [31:0] cpu_free;  // chỗ trống của FIFO CPU; CPU_FIFO_LVL.free cắt ở 255
  assign cpu_free = 32'(CpuFifoDepth) - 32'(cpu_depth);

  always_comb begin
    hw2reg                            = '0;
    hw2reg.id_id                      = 32'h5348_4132;  // "SHA2"
    hw2reg.cfg_num_cores              = 8'(NumCores);
    hw2reg.cfg_res_log2               = 8'($clog2(ResFifoDepth));
    hw2reg.cfg_has_hmac               = 1'b1;
    hw2reg.cfg_has_chunking           = 1'b1;
    hw2reg.cfg_in_log2                = 4'($clog2(InFifoDepth));
    hw2reg.status_busy                = 8'(lane_busy);
    hw2reg.status_res_empty           = res_empty;
    hw2reg.status_res_full            = res_full;
    hw2reg.status_key_busy            = key_busy;
    hw2reg.irq_status_res_avail_set   = res_avail;
    hw2reg.irq_status_err_set         = |err_pulse;
    // soft_rst xóa cờ lỗi và trạng thái ngắt (REQ-FUNC-009); set cùng cycle vẫn thắng
    hw2reg.irq_status_res_avail_hwclr = soft_rst;
    hw2reg.irq_status_err_hwclr       = soft_rst;
    hw2reg.err_flags_proto_hwclr      = soft_rst;
    hw2reg.err_flags_keyslot_hwclr    = soft_rst;
    hw2reg.err_flags_cpu_full_hwclr   = soft_rst;
    hw2reg.err_flags_mode_hwclr       = soft_rst;
    hw2reg.err_flags_proto_set        = err_pulse[ErrProto];
    hw2reg.err_flags_keyslot_set      = err_pulse[ErrKeySlot];
    hw2reg.err_flags_cpu_full_set     = err_pulse[ErrCpuFull];
    hw2reg.err_flags_mode_set         = err_pulse[ErrMode];
    hw2reg.perf_cycles_cycles         = perf_cycles_q;
    hw2reg.perf_blocks_blocks         = perf_blocks_q;
    hw2reg.cpu_fifo_lvl_free          = (cpu_free > 32'd255) ? 8'd255 : cpu_free[7:0];
    hw2reg.key_status_valid           = key_valid;
    hw2reg.key_status_busy            = key_busy;
    // RES_META: đầu FIFO kết quả lúc đọc; RES_* còn lại: snapshot đã chốt lúc pop
    hw2reg.res_meta_stream_id         = head_m.stream_id;
    hw2reg.res_meta_mode              = head_m.mode;
    hw2reg.res_meta_hmac              = head_m.hmac;
    hw2reg.res_meta_err               = head_m.err;
    hw2reg.res_meta_valid             = head_valid;
    hw2reg.res_frame_id_frame_id      = snap.frame_id;
    hw2reg.res_len_len                = snap.len_bytes;
    hw2reg.res_chunk_chunk_idx        = snap.chunk_idx;
    hw2reg.res_chunk_last_chunk       = snap.last_chunk;
    hw2reg.res_digest0_word           = snap_digest[255:224];
    hw2reg.res_digest1_word           = snap_digest[223:192];
    hw2reg.res_digest2_word           = snap_digest[191:160];
    hw2reg.res_digest3_word           = snap_digest[159:128];
    hw2reg.res_digest4_word           = snap_digest[127:96];
    hw2reg.res_digest5_word           = snap_digest[95:64];
    hw2reg.res_digest6_word           = snap_digest[63:32];
    hw2reg.res_digest7_word           = snap_digest[31:0];
  end

  // Cờ lỗi: ingress (proto, keyslot, mode), keyring (keyslot khi KEY_LEN > 64), ghi CPU_DATA khi đầy
  always_comb begin
    err_pulse = err_set;
    err_pulse[ErrKeySlot] = err_set[ErrKeySlot] | key_err_set;
    err_pulse[ErrCpuFull] = err_set[ErrCpuFull] | cpu_full_set;
  end

  // Ngắt mức
  assign irq_o = (reg2hw.irq_status_res_avail & reg2hw.irq_en_res_avail)
               | (reg2hw.irq_status_err & reg2hw.irq_en_err);

endmodule
