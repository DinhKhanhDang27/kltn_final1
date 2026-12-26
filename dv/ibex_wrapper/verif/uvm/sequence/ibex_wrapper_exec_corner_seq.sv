// File: ibex_wrapper_exec_corner_seq.sv
// Tác giả: Phạm Chí Đạt
// 18 lệnh ALU, nhân, chia với toán hạng biên, so với mô hình; gồm chia cho 0 và tràn.
class ibex_wrapper_exec_corner_seq extends ibex_wrapper_base_seq;
  `uvm_object_utils(ibex_wrapper_exec_corner_seq)
  function new(string name = "ibex_wrapper_exec_corner_seq");
    super.new(name);
  endfunction

  function bit [31:0] model(bit [4:0] f, int a, int b);
    longint sa = a, sb = b, ua = {32'd0, a}, ub = {32'd0, b}, m;
    bit ovf = a == 32'h8000_0000 && b == -1;
    case (f)
      0: return a + b;
      16: return a - b;
      1: return a << b[4:0];
      2: return a < b;
      3: return ua < ub;
      4: return a ^ b;
      5: return a >> b[4:0];
      21: return a >>> b[4:0];
      6: return a | b;
      7: return a & b;
      8: return a * b;
      9: m = sa * sb;
      10: m = sa * ub;
      11: return ({32'd0, a} * {32'd0, b}) >> 32;
      12: return b == 0 ? -1 : ovf ? a : a / b;
      13: return b == 0 ? -1 : 32'(ua / ub);
      14: return b == 0 ? a : ovf ? 0 : a % b;
      default: return b == 0 ? a : 32'(ua % ub);
    endcase
    return m[63:32];
  endfunction

  task body();
    bit [31:0] a[6] = '{32'h8000_0000, 7, 32'hFFFF_FFFF, 32'h8000_0000, 0, 32'h7FFF_FFFF};
    bit [31:0] b[6] = '{32'hFFFF_FFFF, 0, 32'hFFFF_FFFF, 32'd31, 32'd5, 32'd33};
    bit [4:0] f[18] = '{0, 16, 1, 2, 3, 4, 5, 21, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15};
    int unsigned k = 0;
    prologue();
    foreach (a[i]) begin
      li(2, a[i]);
      li(3, b[i]);
      foreach (f[j]) begin
        op(alu(f[j], 4, 2, 3));
        op(sw(4, 1, 12'(4 * k++)));
      end
    end
    epilogue();
    run_prog();
    k = 0;
    foreach (a[i])
      foreach (f[j]) begin
        mem_chk(Data + 4 * k, model(f[j], a[i], b[i]), $sformatf(
                "op %0d with 0x%0h, 0x%0h", f[j], a[i], b[i]));
        k++;
      end
  endtask
endclass
