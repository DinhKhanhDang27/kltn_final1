module prim_fifo_sync (
	clk_i,
	rst_ni,
	clr_i,
	wvalid_i,
	wready_o,
	wdata_i,
	rvalid_o,
	rready_i,
	rdata_o,
	depth_o
);
	reg _sv2v_0;
	parameter [31:0] Width = 32;
	parameter [31:0] Depth = 16;
	input wire clk_i;
	input wire rst_ni;
	input wire clr_i;
	input wire wvalid_i;
	output wire wready_o;
	input wire [Width - 1:0] wdata_i;
	output wire rvalid_o;
	input wire rready_i;
	output wire [Width - 1:0] rdata_o;
	output wire [$clog2(Depth):0] depth_o;
	localparam [31:0] PtrWidth = $clog2(Depth);
	generate
		if ((Depth < 2) || ((Depth & (Depth - 1)) != 0)) begin : g_bad_depth
			initial $display("Error [elaboration] /home/chidat/project_sha256_soc/hw/prim/prim_fifo_sync/rtl/prim_fifo_sync.sv:48:5 - prim_fifo_sync.g_bad_depth\n msg: ", "prim_fifo_sync: parameter Depth must be a power of 2 and >= 2");
		end
	endgenerate
	reg [PtrWidth:0] wptr_d;
	reg [PtrWidth:0] wptr_q;
	reg [PtrWidth:0] rptr_d;
	reg [PtrWidth:0] rptr_q;
	reg [PtrWidth:0] wptr_vis_q;
	reg [Width - 1:0] rdata_q;
	wire wr_en;
	wire rd_en;
	assign depth_o = wptr_q - rptr_q;
	function automatic [((PtrWidth + 0) >= 0 ? PtrWidth + 1 : 1 - (PtrWidth + 0)) - 1:0] sv2v_cast_A41DD;
		input reg [((PtrWidth + 0) >= 0 ? PtrWidth + 1 : 1 - (PtrWidth + 0)) - 1:0] inp;
		sv2v_cast_A41DD = inp;
	endfunction
	assign wready_o = depth_o != sv2v_cast_A41DD(Depth);
	assign rvalid_o = rptr_q != wptr_vis_q;
	assign wr_en = wvalid_i && wready_o;
	assign rd_en = rvalid_o && rready_i;
	function automatic signed [((PtrWidth + 0) >= 0 ? PtrWidth + 1 : 1 - (PtrWidth + 0)) - 1:0] sv2v_cast_A41DD_signed;
		input reg signed [((PtrWidth + 0) >= 0 ? PtrWidth + 1 : 1 - (PtrWidth + 0)) - 1:0] inp;
		sv2v_cast_A41DD_signed = inp;
	endfunction
	always @(*) begin
		if (_sv2v_0)
			;
		wptr_d = wptr_q;
		rptr_d = rptr_q;
		if (clr_i) begin
			wptr_d = 1'sb0;
			rptr_d = 1'sb0;
		end
		else begin
			if (wr_en)
				wptr_d = wptr_q + sv2v_cast_A41DD_signed(1);
			if (rd_en)
				rptr_d = rptr_q + sv2v_cast_A41DD_signed(1);
		end
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			wptr_q <= 1'sb0;
			rptr_q <= 1'sb0;
			wptr_vis_q <= 1'sb0;
		end
		else begin
			wptr_q <= wptr_d;
			rptr_q <= rptr_d;
			wptr_vis_q <= (clr_i ? {(PtrWidth >= 0 ? PtrWidth + 1 : 1 - PtrWidth) {1'sb0}} : wptr_q);
		end
	reg [Width - 1:0] mem_q [0:Depth - 1];
	always @(posedge clk_i) begin
		if (wr_en)
			mem_q[wptr_q[PtrWidth - 1:0]] <= wdata_i;
		rdata_q <= mem_q[rptr_d[PtrWidth - 1:0]];
	end
	assign rdata_o = rdata_q;
	initial _sv2v_0 = 0;
endmodule
module uart_reg_top (
	clk_i,
	rst_ni,
	apb_req_i,
	apb_rsp_o,
	reg2hw_o,
	hw2reg_i
);
	reg _sv2v_0;
	input wire clk_i;
	input wire rst_ni;
	localparam [31:0] apb_pkg_AddrWidth = 32;
	localparam [31:0] apb_pkg_DataWidth = 32;
	input wire [73:0] apb_req_i;
	output wire [33:0] apb_rsp_o;
	output wire [50:0] reg2hw_o;
	input wire [28:0] hw2reg_i;
	localparam [31:0] uart_reg_pkg_UART_ADDR_WIDTH = 5;
	wire [4:0] addr;
	wire [31:0] wdata;
	reg [31:0] rdata;
	wire access;
	wire full_strb;
	wire addr_hit;
	wire err;
	wire wr_ok;
	wire rd_ok;
	assign addr = apb_req_i[43:39];
	assign wdata = apb_req_i[38-:32];
	assign access = apb_req_i[73] & apb_req_i[72];
	assign full_strb = apb_req_i[6-:4] == 4'b1111;
	assign err = access & (~addr_hit | (apb_req_i[71] & ~full_strb));
	assign wr_ok = (access & apb_req_i[71]) & ~err;
	assign rd_ok = (access & ~apb_req_i[71]) & ~err;
	wire unused_apb;
	assign unused_apb = ^apb_req_i;
	wire hit_intr_state;
	localparam [4:0] uart_reg_pkg_UART_INTR_STATE_OFFSET = 5'h00;
	assign hit_intr_state = addr == uart_reg_pkg_UART_INTR_STATE_OFFSET;
	wire we_intr_state;
	assign we_intr_state = wr_ok & hit_intr_state;
	reg intr_state_tx_watermark_q;
	wire intr_state_tx_watermark_d;
	wire intr_state_tx_watermark_clr;
	assign intr_state_tx_watermark_clr = {we_intr_state} & wdata[0];
	assign intr_state_tx_watermark_d = (intr_state_tx_watermark_q & ~intr_state_tx_watermark_clr) | hw2reg_i[28];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_tx_watermark_q <= 1'h0;
		else
			intr_state_tx_watermark_q <= intr_state_tx_watermark_d;
	assign reg2hw_o[50] = intr_state_tx_watermark_q;
	reg intr_state_rx_watermark_q;
	wire intr_state_rx_watermark_d;
	wire intr_state_rx_watermark_clr;
	assign intr_state_rx_watermark_clr = {we_intr_state} & wdata[1];
	assign intr_state_rx_watermark_d = (intr_state_rx_watermark_q & ~intr_state_rx_watermark_clr) | hw2reg_i[27];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_rx_watermark_q <= 1'h0;
		else
			intr_state_rx_watermark_q <= intr_state_rx_watermark_d;
	assign reg2hw_o[49] = intr_state_rx_watermark_q;
	reg intr_state_tx_empty_q;
	wire intr_state_tx_empty_d;
	wire intr_state_tx_empty_clr;
	assign intr_state_tx_empty_clr = {we_intr_state} & wdata[2];
	assign intr_state_tx_empty_d = (intr_state_tx_empty_q & ~intr_state_tx_empty_clr) | hw2reg_i[26];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_tx_empty_q <= 1'h0;
		else
			intr_state_tx_empty_q <= intr_state_tx_empty_d;
	assign reg2hw_o[48] = intr_state_tx_empty_q;
	reg intr_state_rx_overflow_q;
	wire intr_state_rx_overflow_d;
	wire intr_state_rx_overflow_clr;
	assign intr_state_rx_overflow_clr = {we_intr_state} & wdata[3];
	assign intr_state_rx_overflow_d = (intr_state_rx_overflow_q & ~intr_state_rx_overflow_clr) | hw2reg_i[25];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_rx_overflow_q <= 1'h0;
		else
			intr_state_rx_overflow_q <= intr_state_rx_overflow_d;
	assign reg2hw_o[47] = intr_state_rx_overflow_q;
	reg intr_state_rx_frame_err_q;
	wire intr_state_rx_frame_err_d;
	wire intr_state_rx_frame_err_clr;
	assign intr_state_rx_frame_err_clr = {we_intr_state} & wdata[4];
	assign intr_state_rx_frame_err_d = (intr_state_rx_frame_err_q & ~intr_state_rx_frame_err_clr) | hw2reg_i[24];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_rx_frame_err_q <= 1'h0;
		else
			intr_state_rx_frame_err_q <= intr_state_rx_frame_err_d;
	assign reg2hw_o[46] = intr_state_rx_frame_err_q;
	wire hit_intr_enable;
	localparam [4:0] uart_reg_pkg_UART_INTR_ENABLE_OFFSET = 5'h04;
	assign hit_intr_enable = addr == uart_reg_pkg_UART_INTR_ENABLE_OFFSET;
	wire we_intr_enable;
	assign we_intr_enable = wr_ok & hit_intr_enable;
	reg intr_enable_tx_watermark_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_tx_watermark_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_tx_watermark_q <= wdata[0];
	assign reg2hw_o[45] = intr_enable_tx_watermark_q;
	reg intr_enable_rx_watermark_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_rx_watermark_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_rx_watermark_q <= wdata[1];
	assign reg2hw_o[44] = intr_enable_rx_watermark_q;
	reg intr_enable_tx_empty_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_tx_empty_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_tx_empty_q <= wdata[2];
	assign reg2hw_o[43] = intr_enable_tx_empty_q;
	reg intr_enable_rx_overflow_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_rx_overflow_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_rx_overflow_q <= wdata[3];
	assign reg2hw_o[42] = intr_enable_rx_overflow_q;
	reg intr_enable_rx_frame_err_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_rx_frame_err_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_rx_frame_err_q <= wdata[4];
	assign reg2hw_o[41] = intr_enable_rx_frame_err_q;
	wire hit_ctrl;
	localparam [4:0] uart_reg_pkg_UART_CTRL_OFFSET = 5'h08;
	assign hit_ctrl = addr == uart_reg_pkg_UART_CTRL_OFFSET;
	wire we_ctrl;
	assign we_ctrl = wr_ok & hit_ctrl;
	reg ctrl_tx_en_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			ctrl_tx_en_q <= 1'h0;
		else if (we_ctrl)
			ctrl_tx_en_q <= wdata[0];
	assign reg2hw_o[40] = ctrl_tx_en_q;
	reg ctrl_rx_en_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			ctrl_rx_en_q <= 1'h0;
		else if (we_ctrl)
			ctrl_rx_en_q <= wdata[1];
	assign reg2hw_o[39] = ctrl_rx_en_q;
	reg ctrl_loopback_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			ctrl_loopback_q <= 1'h0;
		else if (we_ctrl)
			ctrl_loopback_q <= wdata[2];
	assign reg2hw_o[38] = ctrl_loopback_q;
	reg [15:0] ctrl_nco_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			ctrl_nco_q <= 16'h0970;
		else if (we_ctrl)
			ctrl_nco_q <= wdata[31:16];
	assign reg2hw_o[37-:16] = ctrl_nco_q;
	wire hit_status;
	localparam [4:0] uart_reg_pkg_UART_STATUS_OFFSET = 5'h0c;
	assign hit_status = addr == uart_reg_pkg_UART_STATUS_OFFSET;
	wire hit_rdata;
	localparam [4:0] uart_reg_pkg_UART_RDATA_OFFSET = 5'h10;
	assign hit_rdata = addr == uart_reg_pkg_UART_RDATA_OFFSET;
	wire re_rdata;
	assign re_rdata = rd_ok & hit_rdata;
	reg rdata_re_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			rdata_re_q <= 1'b0;
		else
			rdata_re_q <= re_rdata;
	assign reg2hw_o[21] = rdata_re_q;
	wire hit_wdata;
	localparam [4:0] uart_reg_pkg_UART_WDATA_OFFSET = 5'h14;
	assign hit_wdata = addr == uart_reg_pkg_UART_WDATA_OFFSET;
	wire we_wdata;
	assign we_wdata = wr_ok & hit_wdata;
	reg [7:0] wdata_data_q;
	reg wdata_data_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			wdata_data_q <= 8'h00;
			wdata_data_qe_q <= 1'b0;
		end
		else begin
			wdata_data_qe_q <= we_wdata;
			if (we_wdata)
				wdata_data_q <= wdata[7:0];
		end
	assign reg2hw_o[20-:8] = wdata_data_q;
	assign reg2hw_o[12] = wdata_data_qe_q;
	wire hit_fifo_ctrl;
	localparam [4:0] uart_reg_pkg_UART_FIFO_CTRL_OFFSET = 5'h18;
	assign hit_fifo_ctrl = addr == uart_reg_pkg_UART_FIFO_CTRL_OFFSET;
	wire we_fifo_ctrl;
	assign we_fifo_ctrl = wr_ok & hit_fifo_ctrl;
	reg fifo_ctrl_rxrst_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			fifo_ctrl_rxrst_q <= 1'h0;
		else
			fifo_ctrl_rxrst_q <= {we_fifo_ctrl} & wdata[0];
	assign reg2hw_o[11] = fifo_ctrl_rxrst_q;
	reg fifo_ctrl_txrst_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			fifo_ctrl_txrst_q <= 1'h0;
		else
			fifo_ctrl_txrst_q <= {we_fifo_ctrl} & wdata[1];
	assign reg2hw_o[10] = fifo_ctrl_txrst_q;
	reg [4:0] fifo_ctrl_rxilvl_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			fifo_ctrl_rxilvl_q <= 5'h01;
		else if (we_fifo_ctrl)
			fifo_ctrl_rxilvl_q <= wdata[6:2];
	assign reg2hw_o[9-:5] = fifo_ctrl_rxilvl_q;
	reg [4:0] fifo_ctrl_txilvl_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			fifo_ctrl_txilvl_q <= 5'h01;
		else if (we_fifo_ctrl)
			fifo_ctrl_txilvl_q <= wdata[11:7];
	assign reg2hw_o[4-:5] = fifo_ctrl_txilvl_q;
	wire hit_fifo_status;
	localparam [4:0] uart_reg_pkg_UART_FIFO_STATUS_OFFSET = 5'h1c;
	assign hit_fifo_status = addr == uart_reg_pkg_UART_FIFO_STATUS_OFFSET;
	assign addr_hit = ((((((hit_intr_state | hit_intr_enable) | hit_ctrl) | hit_status) | hit_rdata) | hit_wdata) | hit_fifo_ctrl) | hit_fifo_status;
	always @(*) begin
		if (_sv2v_0)
			;
		rdata = 1'sb0;
		(* full_case, parallel_case *)
		case (1'b1)
			hit_intr_state: begin
				rdata[0] = intr_state_tx_watermark_q;
				rdata[1] = intr_state_rx_watermark_q;
				rdata[2] = intr_state_tx_empty_q;
				rdata[3] = intr_state_rx_overflow_q;
				rdata[4] = intr_state_rx_frame_err_q;
			end
			hit_intr_enable: begin
				rdata[0] = intr_enable_tx_watermark_q;
				rdata[1] = intr_enable_rx_watermark_q;
				rdata[2] = intr_enable_tx_empty_q;
				rdata[3] = intr_enable_rx_overflow_q;
				rdata[4] = intr_enable_rx_frame_err_q;
			end
			hit_ctrl: begin
				rdata[0] = ctrl_tx_en_q;
				rdata[1] = ctrl_rx_en_q;
				rdata[2] = ctrl_loopback_q;
				rdata[31:16] = ctrl_nco_q;
			end
			hit_status: begin
				rdata[0] = hw2reg_i[23];
				rdata[1] = hw2reg_i[22];
				rdata[2] = hw2reg_i[21];
				rdata[3] = hw2reg_i[20];
				rdata[4] = hw2reg_i[19];
				rdata[5] = hw2reg_i[18];
			end
			hit_rdata: rdata[7:0] = hw2reg_i[17-:8];
			hit_wdata: rdata = 1'sb0;
			hit_fifo_ctrl: begin
				rdata[6:2] = fifo_ctrl_rxilvl_q;
				rdata[11:7] = fifo_ctrl_txilvl_q;
			end
			hit_fifo_status: begin
				rdata[4:0] = hw2reg_i[9-:5];
				rdata[20:16] = hw2reg_i[4-:5];
			end
			default: rdata = 1'sb0;
		endcase
	end
	assign apb_rsp_o[33] = 1'b1;
	assign apb_rsp_o[32-:32] = (err ? {32 {1'sb0}} : rdata);
	assign apb_rsp_o[0] = err;
	initial _sv2v_0 = 0;
endmodule
module uart_tx (
	clk_i,
	rst_ni,
	tick_x16_i,
	en_i,
	fifo_rvalid_i,
	fifo_rready_o,
	fifo_rdata_i,
	idle_o,
	tx_o
);
	reg _sv2v_0;
	input wire clk_i;
	input wire rst_ni;
	input wire tick_x16_i;
	input wire en_i;
	input wire fifo_rvalid_i;
	output reg fifo_rready_o;
	input wire [7:0] fifo_rdata_i;
	output wire idle_o;
	output wire tx_o;
	localparam [3:0] BitStop = 4'd9;
	reg active_d;
	reg active_q;
	reg [3:0] cnt_d;
	reg [3:0] cnt_q;
	reg [3:0] bit_d;
	reg [3:0] bit_q;
	reg [7:0] shreg_d;
	reg [7:0] shreg_q;
	reg line_d;
	reg line_q;
	wire start_new;
	assign start_new = en_i && fifo_rvalid_i;
	always @(*) begin
		if (_sv2v_0)
			;
		active_d = active_q;
		cnt_d = cnt_q;
		bit_d = bit_q;
		shreg_d = shreg_q;
		line_d = line_q;
		fifo_rready_o = 1'b0;
		if (tick_x16_i) begin
			if (!active_q) begin
				if (start_new) begin
					fifo_rready_o = 1'b1;
					shreg_d = fifo_rdata_i;
					active_d = 1'b1;
					bit_d = 4'd0;
					cnt_d = 4'd0;
					line_d = 1'b0;
				end
			end
			else if (cnt_q != 4'd15)
				cnt_d = cnt_q + 4'd1;
			else begin
				cnt_d = 4'd0;
				if (bit_q == BitStop) begin
					active_d = 1'b0;
					line_d = 1'b1;
					if (start_new) begin
						fifo_rready_o = 1'b1;
						shreg_d = fifo_rdata_i;
						active_d = 1'b1;
						bit_d = 4'd0;
						line_d = 1'b0;
					end
				end
				else begin
					bit_d = bit_q + 4'd1;
					line_d = (bit_d == BitStop ? 1'b1 : shreg_q[bit_q[2:0]]);
				end
			end
		end
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			active_q <= 1'b0;
			cnt_q <= 4'd0;
			bit_q <= 4'd0;
			shreg_q <= 8'd0;
			line_q <= 1'b1;
		end
		else begin
			active_q <= active_d;
			cnt_q <= cnt_d;
			bit_q <= bit_d;
			shreg_q <= shreg_d;
			line_q <= line_d;
		end
	assign idle_o = !active_q;
	assign tx_o = line_q;
	initial _sv2v_0 = 0;
endmodule
module uart_rx (
	clk_i,
	rst_ni,
	tick_x16_i,
	en_i,
	rx_i,
	wvalid_o,
	wdata_o,
	frame_err_o,
	idle_o
);
	reg _sv2v_0;
	input wire clk_i;
	input wire rst_ni;
	input wire tick_x16_i;
	input wire en_i;
	input wire rx_i;
	output reg wvalid_o;
	output wire [7:0] wdata_o;
	output reg frame_err_o;
	output wire idle_o;
	reg [1:0] state_d;
	reg [1:0] state_q;
	reg [3:0] cnt_d;
	reg [3:0] cnt_q;
	reg [2:0] bit_d;
	reg [2:0] bit_q;
	reg [7:0] shreg_d;
	reg [7:0] shreg_q;
	reg sync1_q;
	reg sync2_q;
	reg sync3_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			sync1_q <= 1'b1;
			sync2_q <= 1'b1;
			sync3_q <= 1'b1;
		end
		else begin
			sync1_q <= rx_i;
			sync2_q <= sync1_q;
			sync3_q <= sync2_q;
		end
	wire falling;
	assign falling = sync3_q && !sync2_q;
	always @(*) begin
		if (_sv2v_0)
			;
		state_d = state_q;
		cnt_d = cnt_q;
		bit_d = bit_q;
		shreg_d = shreg_q;
		wvalid_o = 1'b0;
		frame_err_o = 1'b0;
		if (!en_i)
			state_d = 2'd0;
		else
			(* full_case, parallel_case *)
			case (state_q)
				2'd0:
					if (falling) begin
						state_d = 2'd1;
						cnt_d = 4'd0;
					end
				2'd1:
					if (tick_x16_i) begin
						if (cnt_q != 4'd7)
							cnt_d = cnt_q + 4'd1;
						else if (!sync2_q) begin
							state_d = 2'd2;
							cnt_d = 4'd0;
							bit_d = 3'd0;
						end
						else
							state_d = 2'd0;
					end
				2'd2:
					if (tick_x16_i) begin
						if (cnt_q != 4'd15)
							cnt_d = cnt_q + 4'd1;
						else begin
							cnt_d = 4'd0;
							shreg_d = {sync2_q, shreg_q[7:1]};
							bit_d = bit_q + 3'd1;
							if (bit_q == 3'd7)
								state_d = 2'd3;
						end
					end
				2'd3:
					if (tick_x16_i) begin
						if (cnt_q != 4'd15)
							cnt_d = cnt_q + 4'd1;
						else begin
							state_d = 2'd0;
							if (sync2_q)
								wvalid_o = 1'b1;
							else
								frame_err_o = 1'b1;
						end
					end
				default: state_d = 2'd0;
			endcase
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			state_q <= 2'd0;
			cnt_q <= 4'd0;
			bit_q <= 3'd0;
			shreg_q <= 8'd0;
		end
		else begin
			state_q <= state_d;
			cnt_q <= cnt_d;
			bit_q <= bit_d;
			shreg_q <= shreg_d;
		end
	assign wdata_o = shreg_q;
	assign idle_o = state_q == 2'd0;
	initial _sv2v_0 = 0;
endmodule
module uart (
	clk_i,
	rst_ni,
	apb_req_i,
	apb_rsp_o,
	uart_rx_i,
	uart_tx_o,
	irq_o
);
	input wire clk_i;
	input wire rst_ni;
	localparam [31:0] apb_pkg_AddrWidth = 32;
	localparam [31:0] apb_pkg_DataWidth = 32;
	input wire [73:0] apb_req_i;
	output wire [33:0] apb_rsp_o;
	input wire uart_rx_i;
	output wire uart_tx_o;
	output wire irq_o;
	localparam [31:0] FifoDepth = 16;
	localparam [31:0] LvlW = 5;
	wire [50:0] reg2hw;
	wire [28:0] hw2reg;
	wire tx_fifo_wready;
	wire tx_fifo_rvalid;
	wire tx_fifo_rready;
	wire [7:0] tx_fifo_rdata;
	wire [4:0] tx_depth;
	wire rx_fifo_wready;
	wire rx_fifo_rvalid;
	wire [7:0] rx_fifo_rdata;
	wire [4:0] rx_depth;
	uart_reg_top u_reg_top(
		.apb_rsp_o(apb_rsp_o),
		.reg2hw_o(reg2hw),
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.apb_req_i(apb_req_i),
		.hw2reg_i(hw2reg)
	);
	reg [15:0] nco_acc_q;
	wire [15:0] nco_acc_d;
	wire tick_x16;
	assign {tick_x16, nco_acc_d} = {1'b0, nco_acc_q} + {1'b0, reg2hw[37-:16]};
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			nco_acc_q <= 1'sb0;
		else
			nco_acc_q <= nco_acc_d;
	prim_fifo_sync #(
		.Width(8),
		.Depth(FifoDepth)
	) u_tx_fifo(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.clr_i(reg2hw[10]),
		.wvalid_i(reg2hw[12]),
		.wready_o(tx_fifo_wready),
		.wdata_i(reg2hw[20-:8]),
		.rvalid_o(tx_fifo_rvalid),
		.rready_i(tx_fifo_rready),
		.rdata_o(tx_fifo_rdata),
		.depth_o(tx_depth)
	);
	wire tx_idle;
	wire tx_line;
	uart_tx u_tx(
		.fifo_rready_o(tx_fifo_rready),
		.idle_o(tx_idle),
		.tx_o(tx_line),
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.tick_x16_i(tick_x16),
		.en_i(reg2hw[40]),
		.fifo_rvalid_i(tx_fifo_rvalid),
		.fifo_rdata_i(tx_fifo_rdata[7:0])
	);
	assign uart_tx_o = tx_line;
	wire rx_line;
	wire rx_wvalid;
	wire [7:0] rx_wdata;
	wire rx_frame_err;
	wire rx_idle;
	assign rx_line = (reg2hw[38] ? tx_line : uart_rx_i);
	uart_rx u_rx(
		.wvalid_o(rx_wvalid),
		.wdata_o(rx_wdata),
		.frame_err_o(rx_frame_err),
		.idle_o(rx_idle),
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.tick_x16_i(tick_x16),
		.en_i(reg2hw[39]),
		.rx_i(rx_line)
	);
	prim_fifo_sync #(
		.Width(8),
		.Depth(FifoDepth)
	) u_rx_fifo(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.clr_i(reg2hw[11]),
		.wvalid_i(rx_wvalid),
		.wready_o(rx_fifo_wready),
		.wdata_i(rx_wdata),
		.rvalid_o(rx_fifo_rvalid),
		.rready_i(reg2hw[21]),
		.rdata_o(rx_fifo_rdata),
		.depth_o(rx_depth)
	);
	function automatic [4:0] sv2v_cast_7BCE0;
		input reg [4:0] inp;
		sv2v_cast_7BCE0 = inp;
	endfunction
	assign hw2reg[23] = tx_depth == sv2v_cast_7BCE0(FifoDepth);
	assign hw2reg[22] = tx_depth == {LvlW {1'sb0}};
	assign hw2reg[21] = (tx_depth == {LvlW {1'sb0}}) && tx_idle;
	assign hw2reg[20] = rx_depth == sv2v_cast_7BCE0(FifoDepth);
	assign hw2reg[19] = rx_depth == {LvlW {1'sb0}};
	assign hw2reg[18] = rx_idle;
	assign hw2reg[17-:8] = (rx_fifo_rvalid ? rx_fifo_rdata : 8'd0);
	assign hw2reg[9-:5] = tx_depth;
	assign hw2reg[4-:5] = rx_depth;
	assign hw2reg[28] = tx_depth < reg2hw[4-:5];
	assign hw2reg[27] = rx_depth >= reg2hw[9-:5];
	assign hw2reg[26] = tx_depth == {LvlW {1'sb0}};
	assign hw2reg[25] = rx_wvalid && !rx_fifo_wready;
	assign hw2reg[24] = rx_frame_err;
	assign irq_o = ((((reg2hw[50] && reg2hw[45]) || (reg2hw[49] && reg2hw[44])) || (reg2hw[48] && reg2hw[43])) || (reg2hw[47] && reg2hw[42])) || (reg2hw[46] && reg2hw[41]);
	wire unused_tx_wready;
	assign unused_tx_wready = tx_fifo_wready;
endmodule
