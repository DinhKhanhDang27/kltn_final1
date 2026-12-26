// File: sha256_core_seq.sv
// Tác giả: Phạm Chí Đạt
// Lõi nén: ví dụ NIST "abc" một block và thông điệp 56 byte hai block, so giá trị trong FIPS 180-4.
class sha256_core_seq extends sha256_base_seq;
  `uvm_object_utils(sha256_core_seq)
  function new(string name = "sha256_core_seq");
    super.new(name);
  endfunction

  task body();
    bit [255:0] d;
    bit [511:0] b1, b2;
    string s = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    b1 = {24'h616263, 8'h80, 416'd0, 64'd24};
    core_blk(b1, Iv, 0, d);
    sbx.chk_eq(d, 256'hba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad,
               "NIST abc");
    b1 = 0;
    for (int i = 0; i < 56; i++) b1[511-8*i-:8] = s[i];
    b1[63-:8] = 8'h80;
    b2 = 448;
    core_blk(b1, Iv, 0, d);
    core_blk(b2, Cont, 0, d);
    sbx.chk_eq(d, 256'h248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1,
               "NIST two blocks");
  endtask
endclass
