// File: axi_vip_pkg.sv
// Tác giả: Phạm Chí Đạt
// VIP AXI4 dùng chung: master (nhiều giao dịch outstanding), slave có bộ nhớ (chèn chờ, chèn lỗi), monitor kiểm thứ tự.
`include "uvm_macros.svh"
package axi_vip_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;

  class axi_item extends uvm_sequence_item;
    `uvm_object_utils(axi_item)
    bit write;
    bit [11:0] id;
    bit [31:0] addr;
    bit [7:0] len;
    bit [2:0] size = 2;
    bit [1:0] burst = 1;
    bit [2:0] prot;
    bit [31:0] data[$];
    bit [3:0] strb[$];
    bit [1:0] resp[$];  // ghi: một phần tử; đọc: một phần tử mỗi beat
    bit w_first;  // phát W trước AW
    bit done;
    function new(string name = "axi_item");
      super.new(name);
    endfunction
    function bit [1:0] worst();
      worst = 0;
      foreach (resp[i]) if (resp[i] > worst) worst = resp[i];
    endfunction
  endclass

  typedef uvm_sequencer#(axi_item) axi_sequencer;

  // Chuỗi con bị cắt khi reset: driver xóa hàng đợi và đánh dấu mọi item đã xong
  class axi_master_driver extends uvm_driver #(axi_item);
    `uvm_component_utils(axi_master_driver)
    virtual axi_if vif;
    int unsigned   valid_pct     = 100;
    int unsigned   ready_pct     = 100;
    axi_item       awq      [$],        wq[$], arq[$], bpend[$], rpend[$];
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function void flush();
      axi_item all[$] = {awq, wq, arq, bpend, rpend};
      foreach (all[i]) all[i].done = 1;
      awq.delete();
      wq.delete();
      arq.delete();
      bpend.delete();
      rpend.delete();
      vif.awvalid <= 0;
      vif.wvalid  <= 0;
      vif.arvalid <= 0;
      vif.bready  <= 0;
      vif.rready  <= 0;
    endfunction

    task aw_proc();
      forever begin
        while (awq.size() == 0) @(posedge vif.clk);
        while (!rnd_pct(valid_pct)) @(posedge vif.clk);
        if (awq.size() == 0) continue;
        vif.awvalid <= 1;
        vif.awid <= awq[0].id;
        vif.awaddr <= awq[0].addr;
        vif.awlen <= awq[0].len;
        vif.awsize <= awq[0].size;
        vif.awburst <= awq[0].burst;
        vif.awprot <= awq[0].prot;
        do @(posedge vif.clk); while (!vif.awready);
        vif.awvalid <= 0;
        void'(awq.pop_front());
      end
    endtask

    task w_proc();
      forever begin
        while (wq.size() == 0) @(posedge vif.clk);
        for (int i = 0; i <= wq[0].len; i++) begin
          while (!rnd_pct(valid_pct)) @(posedge vif.clk);
          vif.wvalid <= 1;
          vif.wdata  <= wq[0].data[i];
          vif.wstrb  <= wq[0].strb[i];
          vif.wlast  <= (i == wq[0].len);
          do @(posedge vif.clk); while (!vif.wready);
          vif.wvalid <= 0;
        end
        void'(wq.pop_front());
      end
    endtask

    task ar_proc();
      forever begin
        while (arq.size() == 0) @(posedge vif.clk);
        while (!rnd_pct(valid_pct)) @(posedge vif.clk);
        vif.arvalid <= 1;
        vif.arid <= arq[0].id;
        vif.araddr <= arq[0].addr;
        vif.arlen <= arq[0].len;
        vif.arsize <= arq[0].size;
        vif.arburst <= arq[0].burst;
        vif.arprot <= arq[0].prot;
        do @(posedge vif.clk); while (!vif.arready);
        vif.arvalid <= 0;
        void'(arq.pop_front());
      end
    endtask

    // Phản hồi khớp với item cũ nhất cùng ID
    task b_proc();
      int k[$];
      forever begin
        vif.bready <= rnd_pct(ready_pct);
        @(posedge vif.clk);
        if (vif.bvalid && vif.bready) begin
          k = bpend.find_first_index(x) with (x.id == vif.bid);
          if (k.size() == 0) `uvm_error("AXI_MST", $sformatf("unexpected B id=%0h", vif.bid))
          else begin
            bpend[k[0]].resp.push_back(vif.bresp);
            bpend[k[0]].done = 1;
            bpend.delete(k[0]);
          end
        end
      end
    endtask

    task r_proc();
      int k[$];
      axi_item t;
      forever begin
        vif.rready <= rnd_pct(ready_pct);
        @(posedge vif.clk);
        if (vif.rvalid && vif.rready) begin
          k = rpend.find_first_index(x) with (x.id == vif.rid);
          if (k.size() == 0) begin
            `uvm_error("AXI_MST", $sformatf("unexpected R id=%0h", vif.rid))
            continue;
          end
          t = rpend[k[0]];
          t.data.push_back(vif.rdata);
          t.resp.push_back(vif.rresp);
          if (vif.rlast !== (t.data.size() == t.len + 1))
            `uvm_error("AXI_MST", $sformatf(
                       "RLAST=%b at beat %0d of len %0d", vif.rlast, t.data.size(), t.len))
          if (vif.rlast || t.data.size() == t.len + 1) begin
            t.done = 1;
            rpend.delete(k[0]);
          end
        end
      end
    endtask

    task get_proc();
      forever begin
        seq_item_port.get_next_item(req);
        if (req.write) begin
          bpend.push_back(req);
          wq.push_back(req);
          if (req.w_first) repeat (3) @(posedge vif.clk);
          awq.push_back(req);
        end else begin
          rpend.push_back(req);
          arq.push_back(req);
        end
        seq_item_port.item_done();
      end
    endtask

    task run_phase(uvm_phase phase);
      fork
        get_proc();
        forever begin
          wait (vif.rst_n === 1);
          fork
            aw_proc();
            w_proc();
            ar_proc();
            b_proc();
            r_proc();
            @(negedge vif.rst_n);
          join_any
          disable fork;
          flush();
        end
      join
    endtask
  endclass

  // Slave có bộ nhớ word; err_addr/err_resp chèn lỗi theo địa chỉ word; stall_* giữ kênh
  class axi_slave_driver extends uvm_component;
    `uvm_component_utils(axi_slave_driver)
    virtual axi_if vif;
    bit [31:0] mem[bit [31:0]];
    bit [1:0] err_resp[bit [31:0]];
    int unsigned ready_pct = 100;
    int unsigned valid_pct = 100;
    bit stall_r, stall_b, stall_ar, stall_aw, stall_w;
    int unsigned n_wr, n_rd;
    axi_item awq[$], arq[$], bq[$];
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction

    function bit [31:0] peek(bit [31:0] addr);
      return mem.exists(addr >> 2) ? mem[addr>>2] : 0;
    endfunction
    function void poke(bit [31:0] addr, bit [31:0] d);
      mem[addr>>2] = d;
    endfunction

    task ar_proc();
      axi_item t;
      forever begin
        vif.arready <= !stall_ar && rnd_pct(ready_pct);
        @(posedge vif.clk);
        if (vif.arvalid && vif.arready) begin
          t = axi_item::type_id::create("t");
          t.id = vif.arid;
          t.addr = vif.araddr;
          t.len = vif.arlen;
          t.prot = vif.arprot;
          arq.push_back(t);
        end
      end
    endtask

    task r_proc();
      bit [31:0] wa;
      forever begin
        while (arq.size() == 0) @(posedge vif.clk);
        for (int i = 0; i <= arq[0].len; i++) begin
          while (stall_r || !rnd_pct(valid_pct)) @(posedge vif.clk);
          wa = (arq[0].addr >> 2) + i;
          vif.rvalid <= 1;
          vif.rid <= arq[0].id;
          vif.rdata <= mem.exists(wa) ? mem[wa] : 0;
          vif.rresp <= err_resp.exists(wa) ? err_resp[wa] : 0;
          vif.rlast <= (i == arq[0].len);
          do @(posedge vif.clk); while (!vif.rready);
          vif.rvalid <= 0;
        end
        n_rd++;
        void'(arq.pop_front());
      end
    endtask

    task aw_proc();
      axi_item t;
      forever begin
        vif.awready <= !stall_aw && rnd_pct(ready_pct);
        @(posedge vif.clk);
        if (vif.awvalid && vif.awready) begin
          t = axi_item::type_id::create("t");
          t.id = vif.awid;
          t.addr = vif.awaddr;
          t.len = vif.awlen;
          t.prot = vif.awprot;
          awq.push_back(t);
        end
      end
    endtask

    // W có thể đến trước AW: gom beat rồi ghi khi đã có AW
    task w_proc();
      bit [31:0] d[$], wa, old;
      bit [3:0] s  [$];
      bit [1:0] rs;
      forever begin
        d.delete();
        s.delete();
        forever begin
          vif.wready <= !stall_w && rnd_pct(ready_pct);
          @(posedge vif.clk);
          if (vif.wvalid && vif.wready) begin
            d.push_back(vif.wdata);
            s.push_back(vif.wstrb);
            if (vif.wlast) break;
          end
        end
        vif.wready <= 0;
        while (awq.size() == 0) @(posedge vif.clk);
        rs = 0;
        if (d.size() != awq[0].len + 1)
          `uvm_error("AXI_SLV", $sformatf("WLAST after %0d beats, AWLEN=%0d", d.size(), awq[0].len))
        foreach (d[i]) begin
          wa = (awq[0].addr >> 2) + i;
          if (err_resp.exists(wa)) rs = err_resp[wa];
          else begin
            old = mem.exists(wa) ? mem[wa] : 0;
            for (int b = 0; b < 4; b++) if (s[i][b]) old[8*b+:8] = d[i][8*b+:8];
            mem[wa] = old;
          end
        end
        awq[0].resp.push_back(rs);
        bq.push_back(awq.pop_front());
      end
    endtask

    task b_proc();
      forever begin
        while (bq.size() == 0 || stall_b || !rnd_pct(valid_pct)) @(posedge vif.clk);
        vif.bvalid <= 1;
        vif.bid <= bq[0].id;
        vif.bresp <= bq[0].resp[0];
        do @(posedge vif.clk); while (!vif.bready);
        vif.bvalid <= 0;
        n_wr++;
        void'(bq.pop_front());
      end
    endtask

    task run_phase(uvm_phase phase);
      forever begin
        wait (vif.rst_n === 1);
        fork
          ar_proc();
          r_proc();
          aw_proc();
          w_proc();
          b_proc();
          @(negedge vif.rst_n);
        join_any
        disable fork;
        awq.delete();
        arq.delete();
        bq.delete();
        vif.arready <= 0;
        vif.rvalid  <= 0;
        vif.awready <= 0;
        vif.wready  <= 0;
        vif.bvalid  <= 0;
      end
    endtask
  endclass

  // Monitor: phát mỗi yêu cầu địa chỉ (đã bắt tay) và giao dịch đã xong
  class axi_monitor extends uvm_monitor;
    `uvm_component_utils(axi_monitor)
    virtual axi_if vif;
    uvm_analysis_port #(axi_item) addr_ap;
    int unsigned n_aw, n_w, n_wlast, n_b, n_ar, n_r, n_rlast;
    function new(string name, uvm_component parent);
      super.new(name, parent);
      addr_ap = new("addr_ap", this);
    endfunction
    function void send(bit w);
      axi_item t = axi_item::type_id::create("t");
      t.write = w;
      t.id    = w ? vif.awid : vif.arid;
      t.addr  = w ? vif.awaddr : vif.araddr;
      t.len   = w ? vif.awlen : vif.arlen;
      t.size  = w ? vif.awsize : vif.arsize;
      t.burst = w ? vif.awburst : vif.arburst;
      t.prot  = w ? vif.awprot : vif.arprot;
      addr_ap.write(t);
    endfunction
    task run_phase(uvm_phase phase);
      forever begin
        @(posedge vif.clk);
        if (vif.rst_n !== 1) continue;
        if (vif.awvalid && vif.awready) begin
          n_aw++;
          send(1);
        end
        if (vif.arvalid && vif.arready) begin
          n_ar++;
          send(0);
        end
        if (vif.wvalid && vif.wready) begin
          n_w++;
          n_wlast += vif.wlast;
        end
        if (vif.bvalid && vif.bready) n_b++;
        if (vif.rvalid && vif.rready) begin
          n_r++;
          n_rlast += vif.rlast;
        end
      end
    endtask
  endclass

  class axi_master_agent extends uvm_agent;
    `uvm_component_utils(axi_master_agent)
    virtual axi_if    vif;
    axi_sequencer     sqr;
    axi_master_driver drv;
    axi_monitor       mon;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      if (!uvm_config_db#(virtual axi_if)::get(this, "", "vif", vif))
        `uvm_fatal("AXI_AGT", "no vif")
      sqr = axi_sequencer::type_id::create("sqr", this);
      drv = axi_master_driver::type_id::create("drv", this);
      mon = axi_monitor::type_id::create("mon", this);
      drv.vif = vif;
      mon.vif = vif;
    endfunction
    function void connect_phase(uvm_phase phase);
      drv.seq_item_port.connect(sqr.seq_item_export);
    endfunction
  endclass

  class axi_slave_agent extends uvm_agent;
    `uvm_component_utils(axi_slave_agent)
    virtual axi_if   vif;
    axi_slave_driver drv;
    axi_monitor      mon;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
    function void build_phase(uvm_phase phase);
      if (!uvm_config_db#(virtual axi_if)::get(this, "", "vif", vif))
        `uvm_fatal("AXI_AGT", "no vif")
      drv = axi_slave_driver::type_id::create("drv", this);
      mon = axi_monitor::type_id::create("mon", this);
      drv.vif = vif;
      mon.vif = vif;
    endfunction
  endclass

  // Sequence gốc cho IP có cổng AXI slave
  class axi_base_seq extends uvm_sequence #(uvm_sequence_item);
    `uvm_object_utils(axi_base_seq)
    axi_sequencer  axi_sqr;
    virtual axi_if axi_vif;
    dv_scoreboard  sb;
    function new(string name = "axi_base_seq");
      super.new(name);
    endfunction

    task send(axi_item t, axi_sequencer sqr = null);
      start_item(t, -1, sqr == null ? axi_sqr : sqr);
      finish_item(t);
    endtask

    task wait_done(axi_item t, int unsigned max_cyc = 5000);
      int unsigned n = 0;
      while (!t.done && n < max_cyc) begin
        @(posedge axi_vif.clk);
        n++;
      end
      if (!t.done) sb.chk(0, $sformatf("AXI transaction 0x%0h did not finish", t.addr));
    endtask

    function axi_item mk(bit w, bit [31:0] addr, bit [7:0] len = 0, bit [11:0] id = 0);
      axi_item t = axi_item::type_id::create("t");
      t.write = w;
      t.addr = addr;
      t.len = len;
      t.id = id;
      if (w)
        for (int i = 0; i <= len; i++) begin
          t.data.push_back(rnd());
          t.strb.push_back(4'hF);
        end
      return t;
    endfunction

    task axi_wr(bit [31:0] addr, bit [31:0] d, bit [1:0] exp = 0, bit [3:0] strb = 4'hF,
                bit [11:0] id = 0);
      axi_item t = mk(1, addr, 0, id);
      t.data[0] = d;
      t.strb[0] = strb;
      send(t);
      wait_done(t);
      sb.chk_eq(t.worst(), exp, $sformatf("BRESP at 0x%0h", addr));
    endtask

    task axi_rd(bit [31:0] addr, output bit [31:0] d, input bit [1:0] exp = 0,
                input bit [11:0] id = 0);
      axi_item t = mk(0, addr, 0, id);
      send(t);
      wait_done(t);
      d = t.data.size() ? t.data[0] : 'x;
      sb.chk_eq(t.worst(), exp, $sformatf("RRESP at 0x%0h", addr));
    endtask

    task axi_rd_chk(bit [31:0] addr, bit [31:0] exp, string what, bit [31:0] mask = '1);
      bit [31:0] d;
      axi_rd(addr, d);
      sb.chk_eq(d & mask, exp & mask, what);
    endtask
  endclass
endpackage
