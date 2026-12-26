// File: axis_vip_pkg.sv
// Tác giả: Phạm Chí Đạt
// VIP AXI4-Stream dùng chung: nguồn (gửi message), đích (ready ngẫu nhiên, gom message). Byte đầu ở tdata[31:24].
`include "uvm_macros.svh"
package axis_vip_pkg;
  timeunit 1ns; timeprecision 1ps;
  import uvm_pkg::*;
  import dv_lib_pkg::*;
  typedef byte unsigned bytes_t[$];

  class axis_item extends uvm_sequence_item;
    `uvm_object_utils(axis_item)
    bytes_t data;
    bit [299:0] user;
    int bad_keep_beat = -1;  // beat có tkeep sai quy ước, giá trị ở bad_keep
    bit [3:0] bad_keep = 4'b0111;
    int last_beat = -1;  // ép vị trí tlast (kiểm lỗi giao thức)
    int max_beats = -1;  // cắt message giữa chừng
    int unsigned n_err_flags;
    function new(string name = "axis_item");
      super.new(name);
    endfunction
    function int unsigned beats();
      return data.size() == 0 ? 1 : (data.size() + 3) / 4;
    endfunction
  endclass

  typedef uvm_sequencer#(axis_item) axis_sequencer;

  class axis_source_driver extends uvm_driver #(axis_item);
    `uvm_component_utils(axis_source_driver)
    virtual axis_if vif;
    int unsigned    valid_pct = 100;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
    task drive(axis_item t);
      int unsigned n = t.beats();
      bit [31:0] d;
      bit [3:0] k;
      for (int i = 0; i < n; i++) begin
        if (i == t.max_beats) break;
        d = 0;
        k = 0;
        for (int b = 0; b < 4; b++)
        if (4 * i + b < t.data.size()) begin
          d[31-8*b-:8] = t.data[4*i+b];
          k[3-b] = 1;
        end
        if (i == t.bad_keep_beat) k = t.bad_keep;
        while (!rnd_pct(valid_pct)) @(posedge vif.clk);
        vif.tvalid <= 1;
        vif.tdata  <= d;
        vif.tkeep  <= k;
        vif.tuser  <= t.user;
        vif.tlast  <= (t.last_beat >= 0) ? (i == t.last_beat) : (i == n - 1);
        do @(posedge vif.clk); while (!vif.tready && vif.rst_n);
        vif.tvalid <= 0;
        if (!vif.rst_n) return;
      end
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

  // Đích: message nhận xong nằm trong msgs[$], tuser đầu message trong users[$]
  class axis_sink extends uvm_component;
    `uvm_component_utils(axis_sink)
    virtual axis_if vif;
    int unsigned    ready_pct     = 100;
    axis_item       msgs     [$];
    int unsigned    n_beats;
    function new(string name, uvm_component parent);
      super.new(name, parent);
    endfunction
    task run_phase(uvm_phase phase);
      axis_item cur = null;
      forever begin
        vif.tready <= rnd_pct(ready_pct);
        @(posedge vif.clk);
        if (vif.rst_n !== 1) begin
          cur = null;
          continue;
        end
        if (vif.tvalid && vif.tready) begin
          n_beats++;
          if (cur == null) begin
            cur = axis_item::type_id::create("m");
            cur.user = vif.tuser;
          end else if (cur.user !== vif.tuser)
            `uvm_error("AXIS_SNK", "tuser changed inside a message")
          for (int b = 0; b < 4; b++) if (vif.tkeep[3-b]) cur.data.push_back(vif.tdata[31-8*b-:8]);
          if (!vif.tlast && vif.tkeep !== 4'hF) `uvm_error("AXIS_SNK", "partial tkeep before tlast")
          if (vif.tlast) begin
            msgs.push_back(cur);
            cur = null;
          end
        end
      end
    endtask
  endclass
endpackage
