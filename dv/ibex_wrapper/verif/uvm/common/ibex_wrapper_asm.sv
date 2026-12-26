// File: ibex_wrapper_asm.sv
// Tác giả: Phạm Chí Đạt
// Bộ ráp RV32IM tối thiểu cho chương trình test.
typedef bit [31:0] ins_t;
localparam ins_t Mret = 32'h3020_0073, Ecall = 32'h0000_0073, Ebreak = 32'h0010_0073, Wfi = 32'h1050_0073;
localparam bit [11:0] Mstatus = 12'h300, Mie = 12'h304, Mtvec = 12'h305, Mepc = 12'h341, Mcause = 12'h342;

// f = {funct7[5], funct7[0], funct3}
function automatic ins_t alu(bit [4:0] f, bit [4:0] rd, bit [4:0] rs1, bit [4:0] rs2);
  return {1'b0, f[4], 4'd0, f[3] & 1'b1, rs2, rs1, f[2:0], rd, 7'h33};
endfunction
function automatic ins_t itype(bit [6:0] op, bit [2:0] f3, bit [4:0] rd, bit [4:0] rs1,
                               bit [11:0] imm);
  return {imm, rs1, f3, rd, op};
endfunction
function automatic ins_t addi(bit [4:0] rd, bit [4:0] rs1, bit [11:0] imm);
  return itype(7'h13, 0, rd, rs1, imm);
endfunction
// f3: 0 lb, 1 lh, 2 lw, 4 lbu, 5 lhu
function automatic ins_t load(bit [2:0] f3, bit [4:0] rd, bit [4:0] rs1, bit [11:0] imm);
  return itype(7'h03, f3, rd, rs1, imm);
endfunction
function automatic ins_t store(bit [2:0] f3, bit [4:0] rs2, bit [4:0] rs1, bit [11:0] imm);
  return {imm[11:5], rs2, rs1, f3, imm[4:0], 7'h23};
endfunction
function automatic ins_t sw(bit [4:0] rs2, bit [4:0] rs1, bit [11:0] imm);
  return store(2, rs2, rs1, imm);
endfunction
function automatic ins_t lui(bit [4:0] rd, bit [19:0] imm);
  return {imm, rd, 7'h37};
endfunction
function automatic ins_t jal(bit [4:0] rd, bit [20:0] o);
  return {o[20], o[10:1], o[11], o[19:12], rd, 7'h6F};
endfunction
function automatic ins_t jalr(bit [4:0] rd, bit [4:0] rs1);
  return itype(7'h67, 0, rd, rs1, 0);
endfunction
function automatic ins_t csrrw(bit [4:0] rd, bit [11:0] csr, bit [4:0] rs1);
  return itype(7'h73, 1, rd, rs1, csr);
endfunction
function automatic ins_t csrr(bit [4:0] rd, bit [11:0] csr);
  return itype(7'h73, 2, rd, 0, csr);
endfunction
