// File: axi_apb_bridge_arbitration_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Đọc và ghi cùng chờ liên tục: hai hướng luân phiên, không hướng nào bị đói.
class axi_apb_bridge_arbitration_corner_seq extends axi_apb_bridge_base_seq;
  `uvm_object_utils(axi_apb_bridge_arbitration_corner_seq)
  function new(string name = "axi_apb_bridge_arbitration_corner_seq");
    super.new(name);
  endfunction

  task body();
    axi_item q[$];
    int unsigned run = 1, worst = 1;
    for (int i = 0; i < 12; i++) begin
      env_h.rsp_h.mem[32'h500+4*i] = rnd();
      q.push_back(one(1, 32'h400 + 4 * i));
      q.push_back(one(0, 32'h500 + 4 * i));
    end
    foreach (q[i]) start_t(q[i]);
    foreach (q[i]) wait_done(q[i]);
    for (int i = 1; i < sbx.order.size(); i++) begin
      run = sbx.order[i] == sbx.order[i-1] ? run + 1 : 1;
      if (run > worst) worst = run;
    end
    sb.chk(worst <= 2, $sformatf("longest run of one direction %0d", worst));
  endtask
endclass
