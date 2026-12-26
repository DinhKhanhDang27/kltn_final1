// File: sha256_cluster_test.sv
// Tác giả: Phạm Chí Đạt
// Một lớp test: dựng env và chạy sequence có tên ở +SEQ_CLASS.
class sha256_cluster_test extends uvm_test;
  `uvm_component_utils(sha256_cluster_test)
  sha256_cluster_env env_h;
  string seq_name;

  function new(string name = "sha256_cluster_test", uvm_component parent = null);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    seq_name = dv_seq_name();
    uvm_top.set_timeout(400ms, 1);
    env_h = sha256_cluster_env::type_id::create("env_h", this);
  endfunction

  task run_phase(uvm_phase phase);
    uvm_object obj;
    sha256_cluster_base_seq seq;
    phase.raise_objection(this);
    obj = uvm_factory::get().create_object_by_name(seq_name);
    if (!$cast(seq, obj) || seq == null) `uvm_fatal("TEST", {"unknown sequence ", seq_name})
    seq.bind_env(env_h);
    wait (env_h.cfg.ctrl_vif.rst_n === 0);
    wait (env_h.cfg.ctrl_vif.rst_n === 1);
    @(posedge env_h.cfg.ctrl_vif.clk);
    `uvm_info("TEST", {"Running ", seq_name}, UVM_LOW)
    seq.start(null);
    repeat (10) @(posedge env_h.cfg.ctrl_vif.clk);
    phase.drop_objection(this);
  endtask
endclass
