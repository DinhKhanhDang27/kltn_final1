// File: sha256_length_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// Mọi độ dài 0 tới 200 byte: đủ vị trí byte 0x80 và trường hợp độ dài sang block mới.
class sha256_length_corner_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_length_corner_seq)
  function new(string name = "sha256_length_corner_seq");
    super.new(name);
  endfunction

  task body();
    for (int unsigned n = 0; n <= 200; n++) msg(rbytes(n));
    drain();
  endtask
endclass
