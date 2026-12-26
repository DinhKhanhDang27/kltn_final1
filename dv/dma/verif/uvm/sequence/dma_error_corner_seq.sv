// File: dma_error_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// RRESP lỗi ở beat đầu, giữa, cuối: vẫn đủ beat, STATUS.err lên, lần sau tự xóa.
class dma_error_corner_seq extends dma_base_seq;
  `uvm_object_utils(dma_error_corner_seq)
  function new(string name = "dma_error_corner_seq");
    super.new(name);
  endfunction

  task body();
    int unsigned at[3] = '{0, 7, 15};
    foreach (at[i]) begin
      mem.err_resp[(32'h600>>2)+at[i]] = i[0] ? 2 : 3;
      xfer(32'h600, 64, 1);
      mem.err_resp.delete();
      xfer(32'h600, 64);
    end
  endtask
endclass
