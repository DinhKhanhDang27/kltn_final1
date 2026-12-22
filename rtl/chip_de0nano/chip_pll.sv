// =============================================================================
// chip_pll.sv — PLL clock hệ thống cho DE0-Nano (Cyclone IV E): CLOCK_50 → clk_sys
//
// Tác giả: Phạm Chí Đạt. Dùng primitive altpll khi tổng hợp bằng Quartus (định nghĩa SYNTHESIS_QUARTUS); mô phỏng và lint
// dùng mô hình hành vi (clock đi thẳng, locked = 1). clk_sys = CLOCK_50 × Mult / Div.
// =============================================================================
module chip_pll #(
    parameter int unsigned Mult = 4,
    parameter int unsigned Div  = 5
) (
    input  logic clk_in_i,
    output logic clk_sys_o,
    output logic locked_o
);

`ifdef SYNTHESIS_QUARTUS
  logic [4:0] clks;
  altpll #(
      .bandwidth_type("AUTO"),
      .clk0_divide_by(Div),
      .clk0_duty_cycle(50),
      .clk0_multiply_by(Mult),
      .clk0_phase_shift("0"),
      .compensate_clock("CLK0"),
      .inclk0_input_frequency(20000),
      .intended_device_family("Cyclone IV E"),
      .lpm_type("altpll"),
      .operation_mode("NORMAL"),
      .pll_type("AUTO"),
      .port_activeclock("PORT_UNUSED"),
      .port_areset("PORT_UNUSED"),
      .port_clkbad0("PORT_UNUSED"),
      .port_clkbad1("PORT_UNUSED"),
      .port_clkloss("PORT_UNUSED"),
      .port_clkswitch("PORT_UNUSED"),
      .port_configupdate("PORT_UNUSED"),
      .port_fbin("PORT_UNUSED"),
      .port_inclk0("PORT_USED"),
      .port_inclk1("PORT_UNUSED"),
      .port_locked("PORT_USED"),
      .port_pfdena("PORT_UNUSED"),
      .port_phasecounterselect("PORT_UNUSED"),
      .port_phasedone("PORT_UNUSED"),
      .port_phasestep("PORT_UNUSED"),
      .port_phaseupdown("PORT_UNUSED"),
      .port_pllena("PORT_UNUSED"),
      .port_scanaclr("PORT_UNUSED"),
      .port_scanclk("PORT_UNUSED"),
      .port_scanclkena("PORT_UNUSED"),
      .port_scandata("PORT_UNUSED"),
      .port_scandataout("PORT_UNUSED"),
      .port_scandone("PORT_UNUSED"),
      .port_scanread("PORT_UNUSED"),
      .port_scanwrite("PORT_UNUSED"),
      .port_clk0("PORT_USED"),
      .port_clk1("PORT_UNUSED"),
      .port_clk2("PORT_UNUSED"),
      .port_clk3("PORT_UNUSED"),
      .port_clk4("PORT_UNUSED"),
      .port_clk5("PORT_UNUSED"),
      .self_reset_on_loss_lock("OFF"),
      .width_clock(5)
  ) u_altpll (
      .inclk({1'b0, clk_in_i}),
      .clk(clks),
      .locked(locked_o),
      .activeclock(),
      .areset(1'b0),
      .clkbad(),
      .clkena({6{1'b1}}),
      .clkloss(),
      .clkswitch(1'b0),
      .configupdate(1'b0),
      .enable0(),
      .enable1(),
      .extclk(),
      .extclkena({4{1'b1}}),
      .fbin(1'b1),
      .fbmimicbidir(),
      .fbout(),
      .fref(),
      .icdrclk(),
      .pfdena(1'b1),
      .phasecounterselect({4{1'b1}}),
      .phasedone(),
      .phasestep(1'b1),
      .phaseupdown(1'b1),
      .pllena(1'b1),
      .scanaclr(1'b0),
      .scanclk(1'b0),
      .scanclkena(1'b1),
      .scandata(1'b0),
      .scandataout(),
      .scandone(),
      .scanread(1'b0),
      .scanwrite(1'b0),
      .sclkout0(),
      .sclkout1(),
      .vcooverrange(),
      .vcounderrange()
  );
  assign clk_sys_o = clks[0];
`else
  // Mô hình hành vi: clock đi thẳng, locked = 1 (Mult/Div bị bỏ qua; chỉ để mô phỏng chức năng)
  assign clk_sys_o = clk_in_i;
  assign locked_o  = 1'b1;
`endif

endmodule
