// File: sha256_scoreboard.sv
// Tác giả: Phạm Chí Đạt
// So digest của engine theo thứ tự message với mô hình tham chiếu; đếm xung proto_err; giữ thời điểm kết quả.
class sha256_scoreboard extends dv_scoreboard;
  `uvm_component_utils(sha256_scoreboard)
  sha256_config cfg;
  bit [255:0] exp[$];
  bit [255:0] last_dg;
  int unsigned n_res, n_proto;
  realtime t_res;

  function new(string name, uvm_component parent);
    super.new(name, parent);

  endfunction

  task run_phase(uvm_phase phase);
    virtual sha256_ctrl_if v = cfg.ctrl_vif;
    bit [255:0] e;
    forever begin
      v.res_ready <= dv_lib_pkg::rnd_pct(v.ready_pct);
      @(posedge v.clk);
      if (v.rst_n !== 1) continue;
      n_proto += (v.proto_err === 1);
      if (v.res_valid && v.res_ready) begin
        n_res++;
        t_res   = $realtime;
        last_dg = v.res_digest;
        if (exp.size() == 0) chk(0, "unexpected digest");
        else begin
          e = exp.pop_front();
          chk_eq(v.res_digest, e, $sformatf("digest %0d", n_res));
        end
      end
    end
  endtask
endclass
