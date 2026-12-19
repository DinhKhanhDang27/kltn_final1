// =============================================================================
// chip_de2115.sv — top theo board DE2-115 (EP4CE115F29C7): PLL, đồng bộ reset, ánh xạ chân board vào top_fpga
//
// Tác giả: Phạm Chí Đạt. Chân board: bảng chân ở fpga/de2-115/DE2_115_pins.qsf (tên cổng theo manual DE2-115 v2.3).
// - clk_sys = CLOCK_50 × ClkMult / ClkDiv (PLL); KEY[0] (nhấn = 0) và PLL locked tạo reset nguồn, nhả đồng bộ clk_sys.
// - UART0 ↔ UART_RXD/UART_TXD. GPIO: gpio_in[17:0] = SW[17:0], gpio_in[20:18] = KEY[3:1] (nhấn = 1), phần còn lại 0;
//   gpio_out[17:0] → LEDR[17:0], gpio_out[25:18] → LEDG[7:0]; LEDG[8] = rst_sys (sáng khi SoC đang chạy).
// - boot_sel_i = SW[17] (D77, D81: 1 = ở lại bộ nạp UART; 0 = chạy ứng dụng nhúng nếu hợp lệ, không thì vẫn vào bộ nạp).
// =============================================================================
module chip_de2115 #(
    parameter int unsigned ClkMult = 4,
    parameter int unsigned ClkDiv = 5,
    parameter int unsigned RomWords = 4096,
    parameter string RomInit = ""
) (
    input logic CLOCK_50,
    input logic [3:0] KEY,
    input logic [17:0] SW,
    output logic [17:0] LEDR,
    output logic [8:0] LEDG,
    input logic UART_RXD,
    output logic UART_TXD
);

  logic clk_sys, pll_locked;
  logic rst_por_n_q, rst_por_n_meta_q;
  logic rst_por_async_n;
  logic [31:0] gpio_in, gpio_out;
  logic rst_sys_n, core_sleep;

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

  assign gpio_in = {11'b0, ~KEY[3:1], SW[17:0]};
  assign LEDR = gpio_out[17:0];
  assign LEDG = {rst_sys_n, gpio_out[25:18]};

  top_fpga #(
      .RomWords(RomWords),
      .RomInit (RomInit)
  ) u_top (
      .clk_i       (clk_sys),
      .rst_por_ni  (rst_por_n_q),
      .pll_locked_i(pll_locked),
      .boot_sel_i  (SW[17]),
      .uart_rx_i   (UART_RXD),
      .uart_tx_o   (UART_TXD),
      .gpio_in_i   (gpio_in),
      .gpio_out_o  (gpio_out),
      .core_sleep_o(core_sleep),
      .rst_sys_no_o(rst_sys_n)
  );

endmodule
