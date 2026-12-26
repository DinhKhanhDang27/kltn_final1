// File: uart_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Kiểm khung phát ra (byte, stop, thời điểm sườn) với hàng đợi mong đợi; kiểm irq = |(STATE & ENABLE) khi đọc.
`uvm_analysis_imp_decl(_frame)
class uart_scoreboard extends dv_scoreboard;
  `uvm_component_utils(uart_scoreboard)
  uvm_analysis_imp #(apb_item, uart_scoreboard) apb_imp;
  uvm_analysis_imp_frame #(uart_frame, uart_scoreboard) frame_imp;
  uart_config cfg;
  bit [7:0] exp_tx[$];  // sequence khai báo byte phải thấy trên chân phát
  uart_frame frames[$];
  bit [4:0] ie;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp   = new("apb_imp", this);
    frame_imp = new("frame_imp", this);
  endfunction

  function void write(apb_item t);
    if (t.slverr) return;
    if (t.write && t.addr == INTR_ENABLE) ie = t.wdata[4:0];
    if (!t.write && t.addr == INTR_STATE)
      chk_eq(cfg.ctrl_vif.irq, |(t.rdata & ie), "irq_o = STATE & ENABLE");
  endfunction

  function void write_frame(uart_frame f);
    bit [7:0] e;
    frames.push_back(f);
    chk(f.stop_ok, "TX stop bit");
    chk(f.dev < 0.1, $sformatf("TX edge off bit grid by %0.3f bit", f.dev));
    // lấy ra biến riêng: xsim 2023.2 mở rộng sai pop_front() đặt trực tiếp trong đối số rộng hơn
    if (exp_tx.size() == 0) chk(0, $sformatf("unexpected TX byte 0x%0h", f.data));
    else begin
      e = exp_tx.pop_front();
      chk_eq(f.data, e, "TX byte");
    end
  endfunction

  function void check_phase(uvm_phase phase);
    chk_eq(exp_tx.size(), 0, "all expected TX bytes seen");
    super.check_phase(phase);
  endfunction
endclass
