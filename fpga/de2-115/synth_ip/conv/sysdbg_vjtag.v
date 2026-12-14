module sysdbg_vjtag_altera (
	rst_ni,
	clk_tck_o,
	rst_tck_no,
	ir_o,
	capture_o,
	shift_o,
	update_o,
	tdi_o,
	tdo_i
);
	parameter [31:0] IrWidth = 5;
	parameter [31:0] InstanceIndex = 0;
	input wire rst_ni;
	output wire clk_tck_o;
	output wire rst_tck_no;
	output wire [IrWidth - 1:0] ir_o;
	output wire capture_o;
	output wire shift_o;
	output wire update_o;
	output wire tdi_o;
	input wire tdo_i;
	reg [1:0] rst_sync_q;
	always @(posedge clk_tck_o or negedge rst_ni) begin : p_rst_sync
		if (!rst_ni)
			rst_sync_q <= 2'b00;
		else
			rst_sync_q <= {rst_sync_q[0], 1'b1};
	end
	assign rst_tck_no = rst_sync_q[1] & rst_ni;
	sld_virtual_jtag #(
		.sld_auto_instance_index("YES"),
		.sld_instance_index(InstanceIndex),
		.sld_ir_width(IrWidth)
	) u_vjtag(
		.tck(clk_tck_o),
		.tdi(tdi_o),
		.ir_in(ir_o),
		.tdo(tdo_i),
		.ir_out(1'sb0),
		.virtual_state_cdr(capture_o),
		.virtual_state_sdr(shift_o),
		.virtual_state_e1dr(),
		.virtual_state_pdr(),
		.virtual_state_e2dr(),
		.virtual_state_udr(update_o),
		.virtual_state_cir(),
		.virtual_state_uir(),
		.tms(),
		.jtag_state_tlr(),
		.jtag_state_rti(),
		.jtag_state_sdrs(),
		.jtag_state_cdr(),
		.jtag_state_sdr(),
		.jtag_state_e1dr(),
		.jtag_state_pdr(),
		.jtag_state_e2dr(),
		.jtag_state_udr(),
		.jtag_state_sirs(),
		.jtag_state_cir(),
		.jtag_state_sir(),
		.jtag_state_e1ir(),
		.jtag_state_pir(),
		.jtag_state_e2ir(),
		.jtag_state_uir()
	);
endmodule
