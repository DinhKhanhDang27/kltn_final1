module gpio_reg_top (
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
	output wire [311:0] reg2hw_o;
	input wire [111:0] hw2reg_i;
	localparam [31:0] gpio_reg_pkg_GPIO_ADDR_WIDTH = 6;
	wire [5:0] addr;
	wire [31:0] wdata;
	reg [31:0] rdata;
	wire access;
	wire full_strb;
	wire addr_hit;
	wire err;
	wire wr_ok;
	wire rd_ok;
	assign addr = apb_req_i[44:39];
	assign wdata = apb_req_i[38-:32];
	assign access = apb_req_i[73] & apb_req_i[72];
	assign full_strb = apb_req_i[6-:4] == 4'b1111;
	assign err = access & (~addr_hit | (apb_req_i[71] & ~full_strb));
	assign wr_ok = (access & apb_req_i[71]) & ~err;
	assign rd_ok = (access & ~apb_req_i[71]) & ~err;
	wire unused_apb;
	assign unused_apb = ^apb_req_i;
	wire hit_data_out;
	localparam [5:0] gpio_reg_pkg_GPIO_DATA_OUT_OFFSET = 6'h00;
	assign hit_data_out = addr == gpio_reg_pkg_GPIO_DATA_OUT_OFFSET;
	wire we_data_out;
	assign we_data_out = wr_ok & hit_data_out;
	reg [31:0] data_out_value_q;
	reg data_out_value_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			data_out_value_q <= 32'h00000000;
			data_out_value_qe_q <= 1'b0;
		end
		else begin
			data_out_value_qe_q <= we_data_out;
			if (we_data_out)
				data_out_value_q <= wdata[31:0];
		end
	assign reg2hw_o[311-:32] = data_out_value_q;
	assign reg2hw_o[279] = data_out_value_qe_q;
	wire hit_out_set;
	localparam [5:0] gpio_reg_pkg_GPIO_OUT_SET_OFFSET = 6'h04;
	assign hit_out_set = addr == gpio_reg_pkg_GPIO_OUT_SET_OFFSET;
	wire we_out_set;
	assign we_out_set = wr_ok & hit_out_set;
	reg [31:0] out_set_mask_q;
	reg out_set_mask_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			out_set_mask_q <= 32'h00000000;
			out_set_mask_qe_q <= 1'b0;
		end
		else begin
			out_set_mask_qe_q <= we_out_set;
			if (we_out_set)
				out_set_mask_q <= wdata[31:0];
		end
	assign reg2hw_o[278-:32] = out_set_mask_q;
	assign reg2hw_o[246] = out_set_mask_qe_q;
	wire hit_out_clr;
	localparam [5:0] gpio_reg_pkg_GPIO_OUT_CLR_OFFSET = 6'h08;
	assign hit_out_clr = addr == gpio_reg_pkg_GPIO_OUT_CLR_OFFSET;
	wire we_out_clr;
	assign we_out_clr = wr_ok & hit_out_clr;
	reg [31:0] out_clr_mask_q;
	reg out_clr_mask_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			out_clr_mask_q <= 32'h00000000;
			out_clr_mask_qe_q <= 1'b0;
		end
		else begin
			out_clr_mask_qe_q <= we_out_clr;
			if (we_out_clr)
				out_clr_mask_q <= wdata[31:0];
		end
	assign reg2hw_o[245-:32] = out_clr_mask_q;
	assign reg2hw_o[213] = out_clr_mask_qe_q;
	wire hit_out_tgl;
	localparam [5:0] gpio_reg_pkg_GPIO_OUT_TGL_OFFSET = 6'h0c;
	assign hit_out_tgl = addr == gpio_reg_pkg_GPIO_OUT_TGL_OFFSET;
	wire we_out_tgl;
	assign we_out_tgl = wr_ok & hit_out_tgl;
	reg [31:0] out_tgl_mask_q;
	reg out_tgl_mask_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			out_tgl_mask_q <= 32'h00000000;
			out_tgl_mask_qe_q <= 1'b0;
		end
		else begin
			out_tgl_mask_qe_q <= we_out_tgl;
			if (we_out_tgl)
				out_tgl_mask_q <= wdata[31:0];
		end
	assign reg2hw_o[212-:32] = out_tgl_mask_q;
	assign reg2hw_o[180] = out_tgl_mask_qe_q;
	wire hit_data_out_rb;
	localparam [5:0] gpio_reg_pkg_GPIO_DATA_OUT_RB_OFFSET = 6'h10;
	assign hit_data_out_rb = addr == gpio_reg_pkg_GPIO_DATA_OUT_RB_OFFSET;
	wire hit_data_in;
	localparam [5:0] gpio_reg_pkg_GPIO_DATA_IN_OFFSET = 6'h14;
	assign hit_data_in = addr == gpio_reg_pkg_GPIO_DATA_IN_OFFSET;
	wire hit_intr_rise_en;
	localparam [5:0] gpio_reg_pkg_GPIO_INTR_RISE_EN_OFFSET = 6'h18;
	assign hit_intr_rise_en = addr == gpio_reg_pkg_GPIO_INTR_RISE_EN_OFFSET;
	wire we_intr_rise_en;
	assign we_intr_rise_en = wr_ok & hit_intr_rise_en;
	reg [31:0] intr_rise_en_mask_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_rise_en_mask_q <= 32'h00000000;
		else if (we_intr_rise_en)
			intr_rise_en_mask_q <= wdata[31:0];
	assign reg2hw_o[179-:32] = intr_rise_en_mask_q;
	wire hit_intr_fall_en;
	localparam [5:0] gpio_reg_pkg_GPIO_INTR_FALL_EN_OFFSET = 6'h1c;
	assign hit_intr_fall_en = addr == gpio_reg_pkg_GPIO_INTR_FALL_EN_OFFSET;
	wire we_intr_fall_en;
	assign we_intr_fall_en = wr_ok & hit_intr_fall_en;
	reg [31:0] intr_fall_en_mask_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_fall_en_mask_q <= 32'h00000000;
		else if (we_intr_fall_en)
			intr_fall_en_mask_q <= wdata[31:0];
	assign reg2hw_o[147-:32] = intr_fall_en_mask_q;
	wire hit_intr_status;
	localparam [5:0] gpio_reg_pkg_GPIO_INTR_STATUS_OFFSET = 6'h20;
	assign hit_intr_status = addr == gpio_reg_pkg_GPIO_INTR_STATUS_OFFSET;
	wire we_intr_status;
	assign we_intr_status = wr_ok & hit_intr_status;
	reg [31:0] intr_status_events_q;
	wire [31:0] intr_status_events_d;
	wire [31:0] intr_status_events_clr;
	assign intr_status_events_clr = {32 {we_intr_status}} & wdata[31:0];
	assign intr_status_events_d = (intr_status_events_q & ~intr_status_events_clr) | hw2reg_i[47-:32];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_status_events_q <= 32'h00000000;
		else
			intr_status_events_q <= intr_status_events_d;
	assign reg2hw_o[115-:32] = intr_status_events_q;
	wire hit_intr_en;
	localparam [5:0] gpio_reg_pkg_GPIO_INTR_EN_OFFSET = 6'h24;
	assign hit_intr_en = addr == gpio_reg_pkg_GPIO_INTR_EN_OFFSET;
	wire we_intr_en;
	assign we_intr_en = wr_ok & hit_intr_en;
	reg [31:0] intr_en_mask_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_en_mask_q <= 32'h00000000;
		else if (we_intr_en)
			intr_en_mask_q <= wdata[31:0];
	assign reg2hw_o[83-:32] = intr_en_mask_q;
	wire hit_filter_en;
	localparam [5:0] gpio_reg_pkg_GPIO_FILTER_EN_OFFSET = 6'h28;
	assign hit_filter_en = addr == gpio_reg_pkg_GPIO_FILTER_EN_OFFSET;
	wire we_filter_en;
	assign we_filter_en = wr_ok & hit_filter_en;
	reg [31:0] filter_en_mask_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			filter_en_mask_q <= 32'h00000000;
		else if (we_filter_en)
			filter_en_mask_q <= wdata[31:0];
	assign reg2hw_o[51-:32] = filter_en_mask_q;
	wire hit_filter_cycles;
	localparam [5:0] gpio_reg_pkg_GPIO_FILTER_CYCLES_OFFSET = 6'h2c;
	assign hit_filter_cycles = addr == gpio_reg_pkg_GPIO_FILTER_CYCLES_OFFSET;
	wire we_filter_cycles;
	assign we_filter_cycles = wr_ok & hit_filter_cycles;
	reg [19:0] filter_cycles_cycles_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			filter_cycles_cycles_q <= 20'h00000;
		else if (we_filter_cycles)
			filter_cycles_cycles_q <= wdata[19:0];
	assign reg2hw_o[19-:20] = filter_cycles_cycles_q;
	wire hit_cfg;
	localparam [5:0] gpio_reg_pkg_GPIO_CFG_OFFSET = 6'h30;
	assign hit_cfg = addr == gpio_reg_pkg_GPIO_CFG_OFFSET;
	assign addr_hit = (((((((((((hit_data_out | hit_out_set) | hit_out_clr) | hit_out_tgl) | hit_data_out_rb) | hit_data_in) | hit_intr_rise_en) | hit_intr_fall_en) | hit_intr_status) | hit_intr_en) | hit_filter_en) | hit_filter_cycles) | hit_cfg;
	always @(*) begin
		if (_sv2v_0)
			;
		rdata = 1'sb0;
		(* full_case, parallel_case *)
		case (1'b1)
			hit_data_out: rdata = 1'sb0;
			hit_out_set: rdata = 1'sb0;
			hit_out_clr: rdata = 1'sb0;
			hit_out_tgl: rdata = 1'sb0;
			hit_data_out_rb: rdata[31:0] = hw2reg_i[111-:32];
			hit_data_in: rdata[31:0] = hw2reg_i[79-:32];
			hit_intr_rise_en: rdata[31:0] = intr_rise_en_mask_q;
			hit_intr_fall_en: rdata[31:0] = intr_fall_en_mask_q;
			hit_intr_status: rdata[31:0] = intr_status_events_q;
			hit_intr_en: rdata[31:0] = intr_en_mask_q;
			hit_filter_en: rdata[31:0] = filter_en_mask_q;
			hit_filter_cycles: rdata[19:0] = filter_cycles_cycles_q;
			hit_cfg: begin
				rdata[7:0] = hw2reg_i[15-:8];
				rdata[15:8] = hw2reg_i[7-:8];
			end
			default: rdata = 1'sb0;
		endcase
	end
	assign apb_rsp_o[33] = 1'b1;
	assign apb_rsp_o[32-:32] = (err ? {32 {1'sb0}} : rdata);
	assign apb_rsp_o[0] = err;
	initial _sv2v_0 = 0;
endmodule
module gpio_filter (
	clk_i,
	rst_ni,
	pin_i,
	filter_en_i,
	cycles_i,
	val_o
);
	parameter [31:0] Width = 32;
	parameter [31:0] CntWidth = 20;
	input wire clk_i;
	input wire rst_ni;
	input wire [Width - 1:0] pin_i;
	input wire [Width - 1:0] filter_en_i;
	input wire [CntWidth - 1:0] cycles_i;
	output wire [Width - 1:0] val_o;
	reg [Width - 1:0] sync1_q;
	reg [Width - 1:0] sync2_q;
	reg [Width - 1:0] acc_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			sync1_q <= 1'sb0;
			sync2_q <= 1'sb0;
		end
		else begin
			sync1_q <= pin_i;
			sync2_q <= sync1_q;
		end
	genvar _gv_i_1;
	generate
		for (_gv_i_1 = 0; _gv_i_1 < Width; _gv_i_1 = _gv_i_1 + 1) begin : g_bit
			localparam i = _gv_i_1;
			reg [CntWidth - 1:0] cnt_q;
			wire diff;
			wire accept;
			wire [CntWidth:0] cnt_next;
			assign diff = sync2_q[i] != acc_q[i];
			assign cnt_next = {1'b0, cnt_q} + {{CntWidth {1'b0}}, 1'b1};
			assign accept = diff && (cnt_next >= {1'b0, cycles_i});
			always @(posedge clk_i or negedge rst_ni)
				if (!rst_ni) begin
					acc_q[i] <= 1'b0;
					cnt_q <= 1'sb0;
				end
				else if (!filter_en_i[i]) begin
					acc_q[i] <= sync2_q[i];
					cnt_q <= 1'sb0;
				end
				else if (accept) begin
					acc_q[i] <= sync2_q[i];
					cnt_q <= 1'sb0;
				end
				else if (diff)
					cnt_q <= cnt_next[CntWidth - 1:0];
				else
					cnt_q <= 1'sb0;
			assign val_o[i] = (filter_en_i[i] ? acc_q[i] : sync2_q[i]);
		end
	endgenerate
endmodule
module gpio (
	clk_i,
	rst_ni,
	apb_req_i,
	apb_rsp_o,
	gpio_in_i,
	gpio_out_o,
	irq_o
);
	reg _sv2v_0;
	parameter [31:0] NumOut = 32;
	parameter [31:0] NumIn = 32;
	input wire clk_i;
	input wire rst_ni;
	localparam [31:0] apb_pkg_AddrWidth = 32;
	localparam [31:0] apb_pkg_DataWidth = 32;
	input wire [73:0] apb_req_i;
	output wire [33:0] apb_rsp_o;
	input wire [NumIn - 1:0] gpio_in_i;
	output wire [NumOut - 1:0] gpio_out_o;
	output wire irq_o;
	localparam [31:0] FilterCntWidth = 20;
	generate
		if ((NumOut < 1) || (NumOut > 32)) begin : g_bad_num_out
			initial $display("Error [elaboration] /home/chidat/project_sha256_soc/hw/ip/gpio/rtl/gpio.sv:39:5 - gpio.g_bad_num_out\n msg: ", "gpio: NumOut must be in 1..32");
		end
		if ((NumIn < 1) || (NumIn > 32)) begin : g_bad_num_in
			initial $display("Error [elaboration] /home/chidat/project_sha256_soc/hw/ip/gpio/rtl/gpio.sv:42:5 - gpio.g_bad_num_in\n msg: ", "gpio: NumIn must be in 1..32");
		end
	endgenerate
	wire [311:0] reg2hw;
	wire [111:0] hw2reg;
	gpio_reg_top u_reg_top(
		.apb_rsp_o(apb_rsp_o),
		.reg2hw_o(reg2hw),
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.apb_req_i(apb_req_i),
		.hw2reg_i(hw2reg)
	);
	reg [NumOut - 1:0] out_q;
	reg [NumOut - 1:0] out_d;
	always @(*) begin
		if (_sv2v_0)
			;
		out_d = out_q;
		if (reg2hw[279])
			out_d = reg2hw[279 + NumOut:280];
		else if (reg2hw[246])
			out_d = out_q | reg2hw[246 + NumOut:247];
		else if (reg2hw[213])
			out_d = out_q & ~reg2hw[213 + NumOut:214];
		else if (reg2hw[180])
			out_d = out_q ^ reg2hw[180 + NumOut:181];
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			out_q <= 1'sb0;
		else
			out_q <= out_d;
	assign gpio_out_o = out_q;
	wire [NumIn - 1:0] in_val;
	reg [NumIn - 1:0] in_val_q;
	wire [NumIn - 1:0] rise;
	wire [NumIn - 1:0] fall;
	wire [NumIn - 1:0] ev_set;
	gpio_filter #(
		.Width(NumIn),
		.CntWidth(FilterCntWidth)
	) u_filter(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.pin_i(gpio_in_i),
		.filter_en_i(reg2hw[19 + NumIn:20]),
		.cycles_i(reg2hw[19-:20]),
		.val_o(in_val)
	);
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			in_val_q <= 1'sb0;
		else
			in_val_q <= in_val;
	assign rise = in_val & ~in_val_q;
	assign fall = ~in_val & in_val_q;
	assign ev_set = (rise & reg2hw[147 + NumIn:148]) | (fall & reg2hw[NumIn + 115:116]);
	function automatic [31:0] sv2v_cast_32;
		input reg [31:0] inp;
		sv2v_cast_32 = inp;
	endfunction
	assign hw2reg[111-:32] = sv2v_cast_32(out_q);
	assign hw2reg[79-:32] = sv2v_cast_32(in_val);
	assign hw2reg[47-:32] = sv2v_cast_32(ev_set);
	function automatic [7:0] sv2v_cast_8;
		input reg [7:0] inp;
		sv2v_cast_8 = inp;
	endfunction
	assign hw2reg[15-:8] = sv2v_cast_8(NumOut);
	assign hw2reg[7-:8] = sv2v_cast_8(NumIn);
	assign irq_o = |(reg2hw[83 + NumIn:84] & reg2hw[NumIn + 51:52]);
	initial _sv2v_0 = 0;
endmodule
