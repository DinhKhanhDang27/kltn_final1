// File: sha256_cluster_key_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Bộ đệm khóa tự xóa sau load, không đọc ngược được, clear vô hiệu slot, KEY_LEN > 64 báo lỗi.
class sha256_cluster_key_corner_seq extends sha256_cluster_base_seq;
  `uvm_object_utils(sha256_cluster_key_corner_seq)
  function new(string name = "sha256_cluster_key_corner_seq");
    super.new(name);
  endfunction

  task body();
    bytes_t k = rbytes(21), z;
    repeat (21) z.push_back(0);
    wr(CTRL, 1);
    load_key(1, k);
    rd_chk(KEY_DATA, 0, "key data not readable");
    msg(str_bytes("keyring check"), 1, 0, 1);
    pop();
    wr(KEY_SEL, 2);
    key_cmd(2, z);
    msg(str_bytes("keyring check"), 2, 0, 2);
    pop();
    wr(KEY_SEL, 1);
    wr(KEY_LEN, 65);
    wr(KEY_CMD, 1);
    clk_n(20);
    rd_chk(KEY_STATUS, 6, "rejected load keeps slots");
    flags(EKey);
    wr(KEY_CMD, 2);
    clk_n(20);
    rd_chk(KEY_STATUS, 4, "slot 1 cleared");
    sbx.expect_err(3, 9, 0, 1);
    raw_send(str_bytes("x"), 3, 9, 0, 1, 1);
    pop();
    flags(EKey);
  endtask
endclass
