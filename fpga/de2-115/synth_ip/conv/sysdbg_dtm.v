module sysdbg_dtm (
	clk_tck_i,
	rst_tck_ni,
	ir_i,
	capture_i,
	shift_i,
	update_i,
	tdi_i,
	tdo_o,
	clk_i,
	rst_ni,
	dmi_req_valid_o,
	dmi_req_ready_i,
	dmi_req_addr_o,
	dmi_req_data_o,
	dmi_req_op_o,
	dmi_resp_valid_i,
	dmi_resp_ready_o,
	dmi_resp_data_i,
	dmi_resp_resp_i,
	dmi_rst_no
);
	reg _sv2v_0;
	parameter [31:0] AbitsWidth = 7;
	parameter [31:0] IdcodeValue = 32'h15d17db3;
	parameter [31:0] IdleCycles = 1;
	input wire clk_tck_i;
	input wire rst_tck_ni;
	input wire [4:0] ir_i;
	input wire capture_i;
	input wire shift_i;
	input wire update_i;
	input wire tdi_i;
	output reg tdo_o;
	input wire clk_i;
	input wire rst_ni;
	output reg dmi_req_valid_o;
	input wire dmi_req_ready_i;
	output wire [AbitsWidth - 1:0] dmi_req_addr_o;
	output wire [31:0] dmi_req_data_o;
	output wire [1:0] dmi_req_op_o;
	input wire dmi_resp_valid_i;
	output wire dmi_resp_ready_o;
	input wire [31:0] dmi_resp_data_i;
	input wire [1:0] dmi_resp_resp_i;
	output reg dmi_rst_no;
	localparam [31:0] DmiLen = AbitsWidth + 34;
	localparam [4:0] IrIdcode = 5'h01;
	localparam [4:0] IrDtmcs = 5'h10;
	localparam [4:0] IrDmi = 5'h11;
	localparam [1:0] OpNop = 2'd0;
	localparam [1:0] OpRead = 2'd1;
	localparam [1:0] OpWrite = 2'd2;
	localparam [1:0] StatOk = 2'd0;
	localparam [1:0] StatFailed = 2'd2;
	localparam [1:0] StatBusy = 2'd3;
	wire sel_idcode;
	wire sel_dtmcs;
	wire sel_dmi;
	assign sel_idcode = ir_i == IrIdcode;
	assign sel_dtmcs = ir_i == IrDtmcs;
	assign sel_dmi = ir_i == IrDmi;
	reg [31:0] idcode_sr_d;
	reg [31:0] idcode_sr_q;
	reg [31:0] dtmcs_sr_d;
	reg [31:0] dtmcs_sr_q;
	reg [DmiLen - 1:0] dmi_sr_d;
	reg [DmiLen - 1:0] dmi_sr_q;
	reg byp_d;
	reg byp_q;
	reg [AbitsWidth - 1:0] addr_d;
	reg [AbitsWidth - 1:0] addr_q;
	reg [31:0] data_d;
	reg [31:0] data_q;
	reg [1:0] op_d;
	reg [1:0] op_q;
	reg [1:0] err_d;
	reg [1:0] err_q;
	reg inflight_d;
	reg inflight_q;
	reg clrwait_d;
	reg clrwait_q;
	reg req_tog_d;
	reg req_tog_q;
	reg clr_tog_d;
	reg clr_tog_q;
	reg rsp_seen_d;
	reg rsp_seen_q;
	reg ack_seen_d;
	reg ack_seen_q;
	reg [1:0] rsp_sync_q;
	reg [1:0] ack_sync_q;
	reg [31:0] rsp_data_q;
	reg [1:0] rsp_resp_q;
	reg rsp_tog_q;
	reg ack_tog_q;
	wire rsp_pending;
	wire ack_pending;
	wire dtmcs_reset_wr;
	wire dtmcs_hardreset_wr;
	reg busy_evt;
	reg fail_evt;
	reg [1:0] cap_stat;
	assign rsp_pending = rsp_sync_q[1] != rsp_seen_q;
	assign ack_pending = ack_sync_q[1] != ack_seen_q;
	assign dtmcs_reset_wr = (update_i && sel_dtmcs) && dtmcs_sr_q[16];
	assign dtmcs_hardreset_wr = (update_i && sel_dtmcs) && dtmcs_sr_q[17];
	function automatic [2:0] sv2v_cast_3;
		input reg [2:0] inp;
		sv2v_cast_3 = inp;
	endfunction
	function automatic [5:0] sv2v_cast_6;
		input reg [5:0] inp;
		sv2v_cast_6 = inp;
	endfunction
	always @(*) begin : p_scan
		if (_sv2v_0)
			;
		idcode_sr_d = idcode_sr_q;
		dtmcs_sr_d = dtmcs_sr_q;
		dmi_sr_d = dmi_sr_q;
		byp_d = byp_q;
		addr_d = addr_q;
		data_d = data_q;
		op_d = op_q;
		err_d = err_q;
		inflight_d = inflight_q;
		clrwait_d = clrwait_q;
		req_tog_d = req_tog_q;
		clr_tog_d = clr_tog_q;
		rsp_seen_d = rsp_seen_q;
		ack_seen_d = ack_seen_q;
		busy_evt = 1'b0;
		fail_evt = 1'b0;
		cap_stat = err_q;
		if (clrwait_q && ack_pending) begin
			ack_seen_d = ack_sync_q[1];
			clrwait_d = 1'b0;
			inflight_d = 1'b0;
		end
		if (!clrwait_q && rsp_pending) begin
			rsp_seen_d = rsp_sync_q[1];
			if (inflight_q) begin
				inflight_d = 1'b0;
				if (op_q == OpRead)
					data_d = rsp_data_q;
				if (rsp_resp_q == StatFailed)
					fail_evt = 1'b1;
				if (rsp_resp_q == StatBusy)
					busy_evt = 1'b1;
			end
		end
		if (capture_i) begin
			if (sel_idcode)
				idcode_sr_d = IdcodeValue;
			if (sel_dtmcs)
				dtmcs_sr_d = {17'h00000, sv2v_cast_3(IdleCycles), err_q, sv2v_cast_6(AbitsWidth), 4'd1};
			if (sel_dmi) begin
				if (inflight_q && (op_q == OpRead)) begin
					busy_evt = 1'b1;
					if (err_q == StatOk)
						cap_stat = StatBusy;
				end
				dmi_sr_d = {addr_q, data_q, cap_stat};
			end
			byp_d = 1'b0;
		end
		if (shift_i) begin
			if (sel_idcode)
				idcode_sr_d = {tdi_i, idcode_sr_q[31:1]};
			else if (sel_dtmcs)
				dtmcs_sr_d = {tdi_i, dtmcs_sr_q[31:1]};
			else if (sel_dmi)
				dmi_sr_d = {tdi_i, dmi_sr_q[DmiLen - 1:1]};
			else
				byp_d = tdi_i;
		end
		if ((update_i && sel_dmi) && ((dmi_sr_q[1:0] == OpRead) || (dmi_sr_q[1:0] == OpWrite))) begin
			if (err_q != StatOk)
				;
			else if (inflight_q)
				busy_evt = 1'b1;
			else begin
				addr_d = dmi_sr_q[DmiLen - 1:34];
				data_d = dmi_sr_q[33:2];
				op_d = dmi_sr_q[1:0];
				inflight_d = 1'b1;
				req_tog_d = ~req_tog_q;
			end
		end
		if (err_q == StatOk) begin
			if (busy_evt)
				err_d = StatBusy;
			if (fail_evt)
				err_d = StatFailed;
		end
		if (dtmcs_reset_wr)
			err_d = StatOk;
		if (dtmcs_hardreset_wr) begin
			err_d = StatOk;
			op_d = OpNop;
			inflight_d = 1'b1;
			clrwait_d = 1'b1;
			clr_tog_d = ~clr_tog_q;
		end
	end
	always @(*) begin : p_tdo
		if (_sv2v_0)
			;
		if (sel_idcode)
			tdo_o = idcode_sr_q[0];
		else if (sel_dtmcs)
			tdo_o = dtmcs_sr_q[0];
		else if (sel_dmi)
			tdo_o = dmi_sr_q[0];
		else
			tdo_o = byp_q;
	end
	always @(posedge clk_tck_i or negedge rst_tck_ni) begin : p_scan_ff
		if (!rst_tck_ni) begin
			idcode_sr_q <= IdcodeValue;
			dtmcs_sr_q <= 1'sb0;
			dmi_sr_q <= 1'sb0;
			byp_q <= 1'b0;
			addr_q <= 1'sb0;
			data_q <= 1'sb0;
			op_q <= OpNop;
			err_q <= StatOk;
			inflight_q <= 1'b0;
			clrwait_q <= 1'b0;
			req_tog_q <= 1'b0;
			clr_tog_q <= 1'b0;
			rsp_seen_q <= 1'b0;
			ack_seen_q <= 1'b0;
			rsp_sync_q <= 2'b00;
			ack_sync_q <= 2'b00;
		end
		else begin
			idcode_sr_q <= idcode_sr_d;
			dtmcs_sr_q <= dtmcs_sr_d;
			dmi_sr_q <= dmi_sr_d;
			byp_q <= byp_d;
			addr_q <= addr_d;
			data_q <= data_d;
			op_q <= op_d;
			err_q <= err_d;
			inflight_q <= inflight_d;
			clrwait_q <= clrwait_d;
			req_tog_q <= req_tog_d;
			clr_tog_q <= clr_tog_d;
			rsp_seen_q <= rsp_seen_d;
			ack_seen_q <= ack_seen_d;
			rsp_sync_q <= {rsp_sync_q[0], rsp_tog_q};
			ack_sync_q <= {ack_sync_q[0], ack_tog_q};
		end
	end
	reg [2:0] dm_state_d;
	reg [2:0] dm_state_q;
	reg [1:0] req_sync_q;
	reg [1:0] clr_sync_q;
	reg req_seen_d;
	reg req_seen_q;
	reg clr_seen_d;
	reg clr_seen_q;
	reg rsp_tog_d;
	reg ack_tog_d;
	reg [31:0] rsp_data_d;
	reg [1:0] rsp_resp_d;
	wire clr_evt;
	reg dmi_rst_nd;
	assign clr_evt = clr_sync_q[1] != clr_seen_q;
	always @(*) begin : p_dm
		if (_sv2v_0)
			;
		dm_state_d = dm_state_q;
		req_seen_d = req_seen_q;
		clr_seen_d = clr_seen_q;
		rsp_tog_d = rsp_tog_q;
		ack_tog_d = ack_tog_q;
		rsp_data_d = rsp_data_q;
		rsp_resp_d = rsp_resp_q;
		dmi_rst_nd = 1'b1;
		dmi_req_valid_o = 1'b0;
		if (clr_evt) begin
			dm_state_d = 3'd3;
			clr_seen_d = clr_sync_q[1];
			dmi_rst_nd = 1'b0;
		end
		else
			(* full_case, parallel_case *)
			case (dm_state_q)
				3'd0:
					if (req_sync_q[1] != req_seen_q)
						dm_state_d = 3'd1;
				3'd1: begin
					dmi_req_valid_o = 1'b1;
					if (dmi_req_ready_i)
						dm_state_d = 3'd2;
				end
				3'd2:
					if (dmi_resp_valid_i) begin
						rsp_data_d = dmi_resp_data_i;
						rsp_resp_d = dmi_resp_resp_i;
						rsp_tog_d = ~rsp_tog_q;
						req_seen_d = ~req_seen_q;
						dm_state_d = 3'd0;
					end
				3'd3: dm_state_d = 3'd4;
				3'd4: begin
					req_seen_d = req_sync_q[1];
					ack_tog_d = ~ack_tog_q;
					dm_state_d = 3'd0;
				end
				default: dm_state_d = 3'd0;
			endcase
	end
	assign dmi_resp_ready_o = 1'b1;
	assign dmi_req_addr_o = addr_q;
	assign dmi_req_data_o = data_q;
	assign dmi_req_op_o = op_q;
	always @(posedge clk_i or negedge rst_ni) begin : p_dm_ff
		if (!rst_ni) begin
			dm_state_q <= 3'd0;
			req_sync_q <= 2'b00;
			clr_sync_q <= 2'b00;
			req_seen_q <= 1'b0;
			clr_seen_q <= 1'b0;
			rsp_tog_q <= 1'b0;
			ack_tog_q <= 1'b0;
			rsp_data_q <= 1'sb0;
			rsp_resp_q <= StatOk;
			dmi_rst_no <= 1'b1;
		end
		else begin
			dm_state_q <= dm_state_d;
			req_sync_q <= {req_sync_q[0], req_tog_q};
			clr_sync_q <= {clr_sync_q[0], clr_tog_q};
			req_seen_q <= req_seen_d;
			clr_seen_q <= clr_seen_d;
			rsp_tog_q <= rsp_tog_d;
			ack_tog_q <= ack_tog_d;
			rsp_data_q <= rsp_data_d;
			rsp_resp_q <= rsp_resp_d;
			dmi_rst_no <= dmi_rst_nd;
		end
	end
	initial _sv2v_0 = 0;
endmodule
