// File: uart_reg_access_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// PSTRB thiếu byte, địa chỉ trống, địa chỉ lệch, ghi vào thanh ghi chỉ đọc, truy cập sát nhau. Cửa sổ 32 byte lặp lại (D62).
class uart_reg_access_corner_seq extends uart_base_seq;
  `uvm_object_utils(uart_reg_access_corner_seq)
  function new(string name = "uart_reg_access_corner_seq");
    super.new(name);
  endfunction

  task body();
    reg_info_t regs[$];
    get_regs(regs);
    chk_bad_access(INTR_ENABLE, 32'h1F, 32'h6);
    foreach (regs[i]) if (regs[i].rw == 0 && regs[i].wo == 0) wr(regs[i].offset, 0);
    chk_back_to_back(INTR_ENABLE, 32'h1F);
    wr(INTR_ENABLE + 32'h20, 32'h15);
    rd_chk(INTR_ENABLE, 32'h15, "32-byte window repeats");
    rd_chk(INTR_ENABLE + 32'hFE0, 32'h15, "last window");
  endtask
endclass
