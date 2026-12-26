// File: gpio_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình GPIO theo chu kỳ (đầu ra, đồng bộ 2 FF, lọc nảy, sườn, ngắt), so gpio_out_o và irq_o ở mọi cạnh clock.
class gpio_scoreboard extends dv_scoreboard;
  `uvm_component_utils(gpio_scoreboard)
  uvm_analysis_imp #(apb_item, gpio_scoreboard) apb_imp;
  gpio_config cfg;
  bit [31:0] omask, imask;
  bit [31:0] out, s1, s2, acc, val_q, status;
  bit [31:0] rise_en, fall_en, intr_en, filt_en;
  bit [19:0] cycles;
  int unsigned cnt[32];
  int pend_op;            // lệnh đầu ra có hiệu lực ở cạnh kế: 0 không, 1 ghi, 2 set, 3 clr, 4 tgl
  bit [31:0] pend_val;
  bit apb_wr;
  bit [31:0] apb_addr, apb_data;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void write(apb_item t);
    // so dữ liệu đọc với trạng thái mô hình trước cạnh; lệnh ghi áp dụng trong step()
    if (t.write && !t.slverr) begin
      apb_wr   = 1;
      apb_addr = t.addr;
      apb_data = t.wdata;
    end
  endfunction

  function void model_reset();
    out = 0;
    s1 = 0;
    s2 = 0;
    acc = 0;
    val_q = 0;
    status = 0;
    rise_en = 0;
    fall_en = 0;
    intr_en = 0;
    filt_en = 0;
    cycles = 0;
    pend_op = 0;
    apb_wr = 0;
    foreach (cnt[i]) cnt[i] = 0;
  endfunction

  function bit [31:0] val();
    return ((filt_en & acc) | (~filt_en & s2)) & imask;
  endfunction

  function void step_filter(int b);
    if (!filt_en[b]) begin
      acc[b] = s2[b];
      cnt[b] = 0;
    end else if (s2[b] == acc[b]) cnt[b] = 0;
    else if (cnt[b] + 1 >= cycles) begin
      acc[b] = s2[b];
      cnt[b] = 0;
    end else cnt[b]++;
  endfunction

  function void step(bit [31:0] pins);
    bit [31:0] v = val(), clr = 0, ev;
    ev = ((v & ~val_q & rise_en) | (~v & val_q & fall_en)) & imask;
    if (apb_wr && apb_addr == INTR_STATUS) clr = apb_data;
    status = (status & ~clr) | ev;
    for (int b = 0; b < 32; b++) step_filter(b);
    val_q = v;
    s2 = s1;
    s1 = pins & imask;
    case (pend_op)
      1: out = pend_val;
      2: out |= pend_val;
      3: out &= ~pend_val;
      4: out ^= pend_val;
      default: ;
    endcase
    out &= omask;
    pend_op = 0;
    if (apb_wr) begin
      pend_val = apb_data;
      case (apb_addr)
        DATA_OUT: pend_op = 1;
        OUT_SET: pend_op = 2;
        OUT_CLR: pend_op = 3;
        OUT_TGL: pend_op = 4;
        INTR_RISE_EN: rise_en = apb_data;
        INTR_FALL_EN: fall_en = apb_data;
        INTR_EN: intr_en = apb_data;
        FILTER_EN: filt_en = apb_data;
        FILTER_CYCLES: cycles = apb_data[19:0];
        default: ;
      endcase
    end
    apb_wr = 0;
  endfunction

  task run_phase(uvm_phase phase);
    omask = 32'hFFFF_FFFF >> (32 - cfg.NumOut);
    imask = 32'hFFFF_FFFF >> (32 - cfg.NumIn);
    model_reset();
    forever begin
      @(posedge cfg.ctrl_vif.clk);
      begin
        virtual apb_if a = cfg.apb_vif;
        logic [31:0] gout = cfg.ctrl_vif.gout, gin = cfg.ctrl_vif.gin;
        logic irq = cfg.ctrl_vif.irq;
        if (cfg.ctrl_vif.rst_n !== 1) begin
          model_reset();
          continue;
        end
        chk_eq(gout, out, "gpio_out_o");
        chk_eq(irq, |(status & intr_en & imask), "irq_o");
        if (a.psel && a.penable && !a.pwrite && !a.pslverr)
          case (a.paddr)
            DATA_IN: chk_eq(a.prdata, val(), "DATA_IN");
            DATA_OUT_RB: chk_eq(a.prdata, out, "DATA_OUT_RB");
            INTR_STATUS: chk_eq(a.prdata, status, "INTR_STATUS");
            default: ;
          endcase
        #0 step(gin);
      end
    end
  endtask
endclass
