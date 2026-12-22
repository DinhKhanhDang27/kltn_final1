// =============================================================================
// chip_de0nano.sv — top theo board DE0-Nano (EP4CE22F17C6): PLL, đồng bộ reset, ánh xạ chân board vào top_fpga
//
// Tác giả: Phạm Chí Đạt. Chân board: bảng chân ở fpga/de0-nano/DE0_Nano_pins.qsf (tên cổng theo manual DE0-Nano v1.9).
// - clk_sys = CLOCK_50 × ClkMult / ClkDiv (PLL); KEY[0] (nhấn = 0) và PLL locked tạo reset nguồn, nhả đồng bộ clk_sys.
// - DE0-Nano không có cổng UART: UART0 ↔ UART_RXD/UART_TXD ở header GPIO_0 (tùy chọn, cần module USB-UART ngoài 3,3 V).
// - GPIO: gpio_in[3:0] = SW[3:0], gpio_in[4] = KEY[1] (nhấn = 1), phần còn lại 0; gpio_out[6:0] → LED[6:0];
//   LED[7] = rst_sys_n (sáng khi SoC đang chạy).
// - boot_sel_i = SW[0] (D77, D81: 1 = ở lại bộ nạp; 0 = chạy ứng dụng nhúng nếu hợp lệ, không thì vẫn vào bộ nạp).
// - JTAG (D108, D109): sysdbg_vjtag_altera (sld_virtual_jtag, cùng cáp USB-Blaster đã nạp bitstream) đưa giao diện
//   quét vào cầu JTAG → AXI của top_fpga. File bọc là fpga_rtl của sysdbg (D110); mô phỏng dùng
//   rtl/sysdbg/sld_virtual_jtag_sim.sv thay cho primitive của Quartus.
// =============================================================================
module chip_de0nano #(
    parameter int unsigned ClkMult = 4,
    parameter int unsigned ClkDiv = 5,
    parameter int unsigned RomWords = 4096,
    parameter int unsigned SramWords = 4096,
    parameter int unsigned NumCores = 1,
    parameter int unsigned InFifoDepth = 1024,
    parameter string RomInit = ""
) (
    input logic CLOCK_50,
    input logic [1:0] KEY,
    input logic [3:0] SW,
    output logic [7:0] LED,
    input logic UART_RXD,
    output logic UART_TXD
);

  logic clk_sys, pll_locked;
  logic rst_por_n_q, rst_por_n_meta_q;
  logic rst_por_async_n;
  logic [31:0] gpio_in, gpio_out;
  logic rst_sys_n, core_sleep;
  logic jtag_tck, jtag_rst_n, jtag_capture, jtag_shift, jtag_update, jtag_tdi, jtag_tdo;
  logic [4:0] jtag_ir;

  chip_pll #(
      .Mult(ClkMult),
      .Div (ClkDiv)
  ) u_pll (
      .clk_in_i (CLOCK_50),
      .clk_sys_o(clk_sys),
      .locked_o (pll_locked)
  );

  // Reset nguồn: bất đồng bộ đặt (KEY[0] nhấn hoặc PLL chưa khóa), nhả đồng bộ với clk_sys
  assign rst_por_async_n = KEY[0] & pll_locked;
  always_ff @(posedge clk_sys or negedge rst_por_async_n) begin
    if (!rst_por_async_n) begin
      rst_por_n_meta_q <= 1'b0;
      rst_por_n_q      <= 1'b0;
    end else begin
      rst_por_n_meta_q <= 1'b1;
      rst_por_n_q      <= rst_por_n_meta_q;
    end
  end

  // Kênh JTAG ảo: instance 0, IR 5 bit (IDCODE 0x01, DTMCS 0x10, DMI 0x11 của sysdbg_dtm)
  sysdbg_vjtag_altera #(
      .IrWidth      (5),
      .InstanceIndex(0)
  ) u_vjtag (
      .rst_ni    (rst_por_n_q),
      .clk_tck_o (jtag_tck),
      .rst_tck_no(jtag_rst_n),
      .ir_o      (jtag_ir),
      .capture_o (jtag_capture),
      .shift_o   (jtag_shift),
      .update_o  (jtag_update),
      .tdi_o     (jtag_tdi),
      .tdo_i     (jtag_tdo)
  );

  assign gpio_in = {27'b0, ~KEY[1], SW};
  assign LED = {rst_sys_n, gpio_out[6:0]};

  top_fpga #(
      .RomWords(RomWords),
      .SramWords(SramWords),
      .NumCores(NumCores),
      .InFifoDepth(InFifoDepth),
      .RomInit(RomInit)
  ) u_top (
      .clk_i         (clk_sys),
      .rst_por_ni    (rst_por_n_q),
      .pll_locked_i  (pll_locked),
      .boot_sel_i    (SW[0]),
      .uart_rx_i     (UART_RXD),
      .uart_tx_o     (UART_TXD),
      .gpio_in_i     (gpio_in),
      .gpio_out_o    (gpio_out),
      .jtag_tck_i    (jtag_tck),
      .jtag_rst_ni   (jtag_rst_n),
      .jtag_ir_i     (jtag_ir),
      .jtag_capture_i(jtag_capture),
      .jtag_shift_i  (jtag_shift),
      .jtag_update_i (jtag_update),
      .jtag_tdi_i    (jtag_tdi),
      .jtag_tdo_o    (jtag_tdo),
      .core_sleep_o  (core_sleep),
      .rst_sys_no_o  (rst_sys_n)
  );

endmodule
