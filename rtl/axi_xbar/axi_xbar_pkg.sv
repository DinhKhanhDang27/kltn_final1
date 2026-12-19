// =============================================================================
// axi_xbar_pkg.sv — hằng số và bố cục bó tín hiệu (bundle) dùng chung trong axi_xbar
//
// Tự viết cho đồ án (D85, D93). Địa chỉ và dữ liệu cố định 32 bit.
// Bó AW/AR (MSB → LSB): id[IdWidth], addr[32], len[8], size[3], burst[2], lock[1], cache[4], prot[3].
// Bó W: data[32], strb[4], last[1].   Bó B: id[IdWidth], resp[2].
// Bó R: id[IdWidth], data[32], resp[2], last[1].
// =============================================================================
package axi_xbar_pkg;

  localparam int unsigned AddrWidth = 32;
  localparam int unsigned DataWidth = 32;
  localparam int unsigned StrbWidth = DataWidth / 8;

  // Độ rộng phần không phải ID của từng bó
  localparam int unsigned AxFieldsWidth = AddrWidth + 8 + 3 + 2 + 1 + 4 + 3;  // 53
  localparam int unsigned WBundleWidth = DataWidth + StrbWidth + 1;  // 37
  localparam int unsigned BFieldsWidth = 2;
  localparam int unsigned RFieldsWidth = DataWidth + 2 + 1;  // 35

  // Vị trí (bit thấp nhất) của từng trường trong bó AW/AR
  localparam int unsigned AxLenLo = 13;
  localparam int unsigned AxAddrLo = 21;
  localparam int unsigned AxIdLo = AxFieldsWidth;  // 53

  // Bản đồ mặc định: 16 vùng 16 MB liên tiếp, vùng i bắt đầu ở i << 24 (dùng khi không truyền SlaveBase)
  function automatic logic [511:0] default_base();
    logic [511:0] r;
    for (int unsigned i = 0; i < 16; i++) r[i*32+:32] = 32'(i) << 24;
    return r;
  endfunction
  localparam logic [511:0] DefaultBase = default_base();

  localparam logic [  1:0] RespSlvErr  = 2'b10;
  localparam logic [  1:0] RespDecErr  = 2'b11;

endpackage
