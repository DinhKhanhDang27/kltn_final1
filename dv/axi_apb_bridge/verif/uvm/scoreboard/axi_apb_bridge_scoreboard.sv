// File: axi_apb_bridge_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// So từng truy cập APB với giao dịch AXI đơn đã phát (địa chỉ, dữ liệu, strobe, prot); burst không được tạo truy cập.
class axi_apb_bridge_scoreboard extends dv_scoreboard;
  `uvm_component_utils(axi_apb_bridge_scoreboard)
  axi_apb_bridge_config cfg;
  uvm_analysis_imp #(apb_acc, axi_apb_bridge_scoreboard) apb_imp;
  axi_item exp_w[$], exp_r[$];
  int unsigned n_apb;
  bit order[$];  // hướng của từng truy cập APB, 1 = ghi

  function new(string name, uvm_component parent);
    super.new(name, parent);
    apb_imp = new("apb_imp", this);
  endfunction

  function void expect_acc(axi_item t);
    if (t.len != 0) return;
    if (t.write) exp_w.push_back(t);
    else exp_r.push_back(t);
  endfunction

  function void write(apb_acc a);
    axi_item t;
    n_apb++;
    order.push_back(a.req.pwrite);
    if ((a.req.pwrite ? exp_w.size() : exp_r.size()) == 0) begin
      chk(0, $sformatf("unexpected APB access 0x%0h", a.req.paddr));
      return;
    end
    t = a.req.pwrite ? exp_w.pop_front() : exp_r.pop_front();
    chk_eq(a.req.paddr, t.addr, "PADDR");
    chk_eq(a.req.pprot, t.prot, "PPROT");
    chk_eq(a.req.pstrb, t.write ? t.strb[0] : 0, "PSTRB");
    if (t.write) chk_eq(a.req.pwdata, t.data[0], "PWDATA");
  endfunction

  function void check_phase(uvm_phase phase);
    chk_eq(exp_w.size() + exp_r.size(), 0, "every single transaction reached APB");
  endfunction
endclass
