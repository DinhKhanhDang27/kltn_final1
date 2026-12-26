// File: timer_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// Mô hình timer theo chu kỳ (prescale, hai kênh, chế độ 64 bit, watchdog, ngắt); so chân ra và mọi lần đọc.
class timer_scoreboard extends dv_scoreboard;
  `uvm_component_utils(timer_scoreboard)
  uvm_analysis_imp #(apb_item, timer_scoreboard) apb_imp;
  timer_config cfg;
  typedef struct {
    bit en, per, done;
    bit [31:0] cmp, cnt;
  } chan_t;
  localparam bit [31:0] Magic = 32'h5045_5421;
  chan_t t[2];
  bit [15:0] pre, div;
  bit [3:0] intr, ie;
  bit mode64;
  bit [63:0] c64;
  bit w_en, w_lock, w_seen, w_rst, w_lockq, w_enlat;
  bit [31:0] w_bark, w_bite, w_cnt;
  bit [7:0] w_bad;
  bit pet_qe;
  bit [31:0] pet_val;

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void write(apb_item t);
    // mô hình lấy bus trực tiếp ở run_phase để đúng từng cạnh
  endfunction

  function void model_reset();
    foreach (t[i]) t[i] = '{cmp: 32'hFFFF_FFFF, default: 0};
    {pre, div, intr, ie, mode64, c64, w_en, w_lock, w_seen, w_rst, w_lockq, w_enlat, w_cnt, w_bad, pet_qe} = 0;
    w_bark = 32'h7FFF_FFFF;
    w_bite = 32'hFFFF_FFFF;
  endfunction

  function bit active();
    return w_lockq ? w_enlat : w_en;
  endfunction

  function bit cfg_ok();
    return w_bark != 0 && w_bark < w_bite;
  endfunction

  function bit [31:0] model_read(bit [31:0] addr);
    case (addr)
      PRESCALE: return div;
      INTR_STATE: return intr;
      INTR_ENABLE: return ie;
      TIMER0_CTRL: return {t[0].done, 5'd0, mode64, t[0].per, t[0].en};
      TIMER0_CMP: return t[0].cmp;
      TIMER0_COUNT: return mode64 ? c64[31:0] : t[0].cnt;
      TIMER1_CTRL: return {t[1].done, 6'd0, t[1].per, t[1].en};
      TIMER1_CMP: return t[1].cmp;
      TIMER1_COUNT: return mode64 ? c64[63:32] : t[1].cnt;
      WDT_CTRL: return {!cfg_ok(), w_lockq, active(), 6'd0, w_lock, w_en};
      WDT_BARK: return w_bark;
      WDT_BITE: return w_bite;
      WDT_COUNT: return w_cnt;
      WDT_BADPET: return w_bad;
      default: return 0;
    endcase
  endfunction

  function bit step_chan(int i, bit tick);
    bit [32:0] nxt = t[i].cnt + 33'd1;
    if (!t[i].en || mode64) begin
      t[i].cnt  = 0;
      t[i].done = 0;
      return 0;
    end
    if (!tick || t[i].done) return 0;
    if (nxt < t[i].cmp) begin
      t[i].cnt = nxt[31:0];
      return 0;
    end
    t[i].cnt  = t[i].per ? 0 : nxt[31:0];
    t[i].done = !t[i].per;
    return 1;
  endfunction

  function bit [1:0] step_wdt(bit tick, bit pause);  // {badpet, bark}
    bit act = active(), good = pet_qe && pet_val == Magic, bad = pet_qe && pet_val != Magic;
    bit bark = 0;
    if (bad && w_bad != 255) w_bad++;
    if (!act || (good && !w_rst)) begin
      w_cnt  = 0;
      w_seen = 0;
    end else if (tick && cfg_ok() && !pause && !w_rst) begin
      w_cnt++;
      if (w_cnt >= w_bark && !w_seen) {bark, w_seen} = 2'b11;
      if (w_cnt >= w_bite) w_rst = 1;
    end
    if (w_lock && act) w_lockq = 1;
    w_enlat = act;
    return {bad, bark};
  endfunction

  function void model_write(bit [31:0] a, bit [31:0] d);
    case (a)
      PRESCALE: div = d[15:0];
      INTR_ENABLE: ie = d[3:0];
      TIMER0_CTRL: {mode64, t[0].per, t[0].en} = d[2:0];
      TIMER0_CMP: t[0].cmp = d;
      TIMER1_CTRL: {t[1].per, t[1].en} = d[1:0];
      TIMER1_CMP: t[1].cmp = d;
      WDT_CTRL: {w_lock, w_en} = d[1:0];
      WDT_BARK: w_bark = d;
      WDT_BITE: w_bite = d;
      default: ;
    endcase
  endfunction

  function void step(bit wr, bit [31:0] a, bit [31:0] d, bit pause);
    bit tick = pre >= div;
    bit [3:0] ev;
    pre = tick ? 0 : pre + 1;
    if (!(t[0].en && mode64)) c64 = 0;
    else if (tick) c64++;
    ev[0] = step_chan(0, tick);
    ev[1] = step_chan(1, tick);
    ev[3:2] = step_wdt(tick, pause);
    intr = (intr & ~(wr && a == INTR_STATE ? d[3:0] : 4'd0)) | ev;
    pet_qe = wr && a == WDT_PET;
    pet_val = d;
    if (wr) model_write(a, d);
  endfunction

  task run_phase(uvm_phase phase);
    virtual apb_if a = cfg.apb_vif;
    model_reset();
    fork
      forever begin
        @(cfg.ctrl_vif.dep);
        c64 = cfg.ctrl_vif.dep_val;
      end
    join_none
    forever begin
      @(posedge cfg.ctrl_vif.clk);
      if (cfg.ctrl_vif.rst_n !== 1) begin
        model_reset();
        continue;
      end
      chk_eq(cfg.ctrl_vif.irq, |(intr & ie), "irq_o");
      chk_eq(cfg.ctrl_vif.wdt_rst, w_rst, "wdt_rst_o");
      chk_eq(cfg.ctrl_vif.irq_timer, t[0].en && mode64 && c64 >= {t[1].cmp, t[0].cmp},
             "irq_timer_o");
      if (a.psel && a.penable && !a.pwrite && !a.pslverr)
        chk_eq(a.prdata, model_read(a.paddr), $sformatf("read 0x%0h", a.paddr));
      step(a.psel && a.penable && a.pwrite && !a.pslverr, a.paddr, a.pwdata, cfg.ctrl_vif.pause);
    end
  endtask
endclass
