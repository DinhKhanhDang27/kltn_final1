// File: apb_vip_pkg.sv
// Tác giả: Phạm Chí Đạt
// VIP APB4 dùng chung: transaction, sequencer, driver (requester), monitor, agent.
`include "uvm_macros.svh"
package apb_vip_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;

  class apb_item extends uvm_sequence_item;
    `uvm_object_utils(apb_item)
    bit        write;
    bit [31:0] addr;
    bit [31:0] wdata;
    bit [ 3:0] strb                                                        = 4'hF;
    bit [31:0] rdata;
    bit        slverr;
    bit        back_to_back;  // không chèn chu kỳ nghỉ sau truyền
    function new(string name = "apb_item");
      super.new(name);
    endfunction
    function string convert2string();
      return $sformatf(
          "%s addr=0x%0h data=0x%0h strb=%b err=%b",
          write ? "WR" : "RD",
          addr,
          write ? wdata : rdata,
          strb,
          slverr
      );
    endfunction
  endclass

  typedef uvm_sequencer#(apb_item) apb_sequencer;

  class apb_driver extends uvm_driver #(apb_item);
    `uvm_component_utils(apb_driver)
    virtual apb_if vif;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    task drive(apb_item t);
      int unsigned waits = 0;
      vif.psel    <= 1;
      vif.penable <= 0;
      vif.pwrite  <= t.write;
      vif.paddr   <= t.addr;
      vif.pwdata  <= t.write ? t.wdata : 0;
      vif.pstrb   <= t.write ? t.strb : 0;
      @(posedge vif.clk);
      vif.penable <= 1;
      do begin
        @(posedge vif.clk);
        waits++;
      end while (vif.pready !== 1 && waits < 1000);
      if (waits >= 1000) `uvm_error("APB_DRV", $sformatf("PREADY timeout at 0x%0h", t.addr))
      t.rdata  = vif.prdata;
      t.slverr = vif.pslverr;
      vif.psel    <= 0;
      vif.penable <= 0;
      if (!t.back_to_back) @(posedge vif.clk);
    endtask

    task run_phase(uvm_phase phase);
      forever begin
        seq_item_port.get_next_item(req);
        if (vif.rst_n !== 1) @(posedge vif.rst_n);
        drive(req);
        seq_item_port.item_done();
      end
    endtask
  endclass

  class apb_monitor extends uvm_monitor;
    `uvm_component_utils(apb_monitor)
    virtual apb_if vif;
    uvm_analysis_port #(apb_item) ap;
    function new(string name, uvm_component parent);
      super.new(name, parent);
      ap = new("ap", this);
    endfunction
    task run_phase(uvm_phase phase);
      apb_item t;
      forever begin
        @(posedge vif.clk);
        if (vif.rst_n === 1 && vif.psel && vif.penable && vif.pready === 1) begin
          t = apb_item::type_id::create("t");
          t.write = vif.pwrite;
          t.addr = vif.paddr;
          t.wdata = vif.pwdata;
          t.strb = vif.pstrb;
          t.rdata = vif.prdata;
          t.slverr = vif.pslverr;
          ap.write(t);
        end
      end
    endtask
  endclass

  class apb_agent extends uvm_agent;
    `uvm_component_utils(apb_agent)
    virtual apb_if vif;
    apb_sequencer  sqr;
    apb_driver     drv;
    apb_monitor    mon;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      if (!uvm_config_db#(virtual apb_if)::get(this, "", "vif", vif))
        `uvm_fatal("APB_AGT", "no vif")
      sqr = apb_sequencer::type_id::create("sqr", this);
      drv = apb_driver::type_id::create("drv", this);
      mon = apb_monitor::type_id::create("mon", this);
      drv.vif = vif;
      mon.vif = vif;
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
  endclass

  // Thanh ghi khai báo cho mô hình APB; sinh từ rtl/<ip>/<ip>_regs.yml (util/flow/uvm_regs.py)
  typedef struct {
    string     name;
    bit [31:0] offset;
    bit [31:0] rw;      // bit đọc lại đúng giá trị đã ghi
    bit [31:0] ro;      // bit phần cứng cấp hoặc w1c: không so trong test thanh ghi
    bit [31:0] wo;      // bit chỉ ghi hoặc xung: đọc ra 0
    bit [31:0] reset;
  } reg_info_t;

  // Sequence gốc cho IP có cổng APB: truy cập thanh ghi và các bước kiểm thanh ghi chung.
  class apb_base_seq extends uvm_sequence #(uvm_sequence_item);
    `uvm_object_utils(apb_base_seq)
    apb_sequencer             apb_sqr;
    dv_lib_pkg::dv_scoreboard sb;
    function new(string name = "apb_base_seq");
      super.new(name);
    endfunction

    task apb_xfer(bit wr, bit [31:0] addr, bit [31:0] data, bit [3:0] strb, bit b2b,
                  output apb_item t);
      t = apb_item::type_id::create("t");
      t.write = wr;
      t.addr = addr;
      t.wdata = data;
      t.strb = strb;
      t.back_to_back = b2b;
      start_item(t, -1, apb_sqr);
      finish_item(t);
    endtask

    task wr(bit [31:0] addr, bit [31:0] data, bit [3:0] strb = 4'hF, bit err = 0, bit b2b = 0);
      apb_item t;
      apb_xfer(1, addr, data, strb, b2b, t);
      sb.chk_eq(t.slverr, err, $sformatf("PSLVERR on write 0x%0h", addr));
    endtask

    task rd(bit [31:0] addr, output bit [31:0] data, input bit err = 0, input bit b2b = 0);
      apb_item t;
      apb_xfer(0, addr, 0, 0, b2b, t);
      data = t.rdata;
      sb.chk_eq(t.slverr, err, $sformatf("PSLVERR on read 0x%0h", addr));
    endtask

    task rd_chk(bit [31:0] addr, bit [31:0] exp, string what, bit [31:0] mask = '1);
      bit [31:0] d;
      rd(addr, d);
      sb.chk_eq(d & mask, exp & mask, what);
    endtask

    task poll(bit [31:0] addr, bit [31:0] mask, bit [31:0] exp, int unsigned max_reads,
              string what);
      bit [31:0] d;
      for (int unsigned i = 0; i < max_reads; i++) begin
        rd(addr, d);
        if ((d & mask) == exp) break;
      end
      sb.chk_eq(d & mask, exp, what);
    endtask

    // Giá trị reset của mọi thanh ghi (bỏ bit do phần cứng cấp)
    task chk_reset_values(const ref reg_info_t regs[$]);
      foreach (regs[i])
        rd_chk(regs[i].offset, regs[i].reset, {regs[i].name, " reset"}, ~regs[i].ro);
    endtask

    // Ghi mẫu và đọc lại phần RW, rồi trả về reset. skip: thanh ghi có tác dụng phụ
    task chk_rw(const ref reg_info_t regs[$], input bit [31:0] pat, input string skip[$]);
      bit skipped;
      foreach (regs[i]) begin
        // so từng tên: `inside` với hàng đợi chuỗi làm xsim 2023.2 dừng đột ngột
        skipped = 0;
        foreach (skip[k]) if (skip[k] == regs[i].name) skipped = 1;
        if (regs[i].rw == 0 || skipped) continue;
        wr(regs[i].offset, pat & regs[i].rw);
        rd_chk(regs[i].offset, pat & regs[i].rw, {regs[i].name, " readback"}, ~regs[i].ro);
        wr(regs[i].offset, regs[i].reset & regs[i].rw);
      end
    endtask

    // Truy cập sai: PSTRB không đủ byte, địa chỉ không có thanh ghi, địa chỉ lệch → PSLVERR và không đổi trạng thái
    task chk_bad_access(bit [31:0] rw_addr, bit [31:0] rw, bit [31:0] unmapped);
      bit [31:0] keep = 32'hA5A5_5A5A & rw;
      wr(rw_addr, keep);
      for (int s = 0; s < 15; s++) wr(rw_addr, ~keep, 4'(s), 1);
      wr(unmapped, '1, 4'hF, 1);
      wr(rw_addr + 1, ~keep, 4'hF, 1);
      begin
        bit [31:0] d;
        rd(unmapped, d, 1);
        sb.chk_eq(d, 0, "PRDATA on unmapped read");
        rd(rw_addr + 2, d, 1);
      end
      rd_chk(rw_addr, keep, "register kept after rejected writes", rw);
    endtask

    // Ghi/đọc sát nhau không chu kỳ nghỉ
    task chk_back_to_back(bit [31:0] addr, bit [31:0] rw, int unsigned n = 8);
      bit [31:0] v, d;
      repeat (n) begin
        v = dv_lib_pkg::rnd() & rw;
        wr(addr, v, 4'hF, 0, 1);
        rd(addr, d, 0, 1);
        sb.chk_eq(d & rw, v, "back-to-back read returns new value");
      end
    endtask
  endclass
endpackage
