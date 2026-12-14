module sysctrl_reg_top (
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
	output wire [76:0] reg2hw_o;
	input wire [74:0] hw2reg_i;
	localparam [31:0] sysctrl_reg_pkg_SYSCTRL_ADDR_WIDTH = 8;
	wire [7:0] addr;
	wire [31:0] wdata;
	reg [31:0] rdata;
	wire access;
	wire full_strb;
	wire addr_hit;
	wire err;
	wire wr_ok;
	wire rd_ok;
	assign addr = apb_req_i[46:39];
	assign wdata = apb_req_i[38-:32];
	assign access = apb_req_i[73] & apb_req_i[72];
	assign full_strb = apb_req_i[6-:4] == 4'b1111;
	assign err = access & (~addr_hit | (apb_req_i[71] & ~full_strb));
	assign wr_ok = (access & apb_req_i[71]) & ~err;
	assign rd_ok = (access & ~apb_req_i[71]) & ~err;
	wire unused_apb;
	assign unused_apb = ^apb_req_i;
	wire hit_id;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_ID_OFFSET = 8'h00;
	assign hit_id = addr == sysctrl_reg_pkg_SYSCTRL_ID_OFFSET;
	wire hit_version;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_VERSION_OFFSET = 8'h04;
	assign hit_version = addr == sysctrl_reg_pkg_SYSCTRL_VERSION_OFFSET;
	wire hit_target;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_TARGET_OFFSET = 8'h08;
	assign hit_target = addr == sysctrl_reg_pkg_SYSCTRL_TARGET_OFFSET;
	wire hit_clk_status;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_CLK_STATUS_OFFSET = 8'h0c;
	assign hit_clk_status = addr == sysctrl_reg_pkg_SYSCTRL_CLK_STATUS_OFFSET;
	wire hit_boot_mode;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_BOOT_MODE_OFFSET = 8'h10;
	assign hit_boot_mode = addr == sysctrl_reg_pkg_SYSCTRL_BOOT_MODE_OFFSET;
	wire hit_reset_cause;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_RESET_CAUSE_OFFSET = 8'h14;
	assign hit_reset_cause = addr == sysctrl_reg_pkg_SYSCTRL_RESET_CAUSE_OFFSET;
	wire we_reset_cause;
	assign we_reset_cause = wr_ok & hit_reset_cause;
	reg reset_cause_por_q;
	wire reset_cause_por_d;
	wire reset_cause_por_clr;
	assign reset_cause_por_clr = {we_reset_cause} & wdata[0];
	assign reset_cause_por_d = (reset_cause_por_q & ~reset_cause_por_clr) | hw2reg_i[3];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			reset_cause_por_q <= 1'h1;
		else
			reset_cause_por_q <= reset_cause_por_d;
	assign reg2hw_o[76] = reset_cause_por_q;
	reg reset_cause_wdt_q;
	wire reset_cause_wdt_d;
	wire reset_cause_wdt_clr;
	assign reset_cause_wdt_clr = {we_reset_cause} & wdata[1];
	assign reset_cause_wdt_d = (reset_cause_wdt_q & ~reset_cause_wdt_clr) | hw2reg_i[2];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			reset_cause_wdt_q <= 1'h0;
		else
			reset_cause_wdt_q <= reset_cause_wdt_d;
	assign reg2hw_o[75] = reset_cause_wdt_q;
	reg reset_cause_sw_q;
	wire reset_cause_sw_d;
	wire reset_cause_sw_clr;
	assign reset_cause_sw_clr = {we_reset_cause} & wdata[2];
	assign reset_cause_sw_d = (reset_cause_sw_q & ~reset_cause_sw_clr) | hw2reg_i[1];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			reset_cause_sw_q <= 1'h0;
		else
			reset_cause_sw_q <= reset_cause_sw_d;
	assign reg2hw_o[74] = reset_cause_sw_q;
	reg reset_cause_dm_q;
	wire reset_cause_dm_d;
	wire reset_cause_dm_clr;
	assign reset_cause_dm_clr = {we_reset_cause} & wdata[3];
	assign reset_cause_dm_d = (reset_cause_dm_q & ~reset_cause_dm_clr) | hw2reg_i[0];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			reset_cause_dm_q <= 1'h0;
		else
			reset_cause_dm_q <= reset_cause_dm_d;
	assign reg2hw_o[73] = reset_cause_dm_q;
	wire hit_soft_reset;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_SOFT_RESET_OFFSET = 8'h18;
	assign hit_soft_reset = addr == sysctrl_reg_pkg_SYSCTRL_SOFT_RESET_OFFSET;
	wire we_soft_reset;
	assign we_soft_reset = wr_ok & hit_soft_reset;
	reg [7:0] soft_reset_key_q;
	reg soft_reset_key_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			soft_reset_key_q <= 8'h00;
			soft_reset_key_qe_q <= 1'b0;
		end
		else begin
			soft_reset_key_qe_q <= we_soft_reset;
			if (we_soft_reset)
				soft_reset_key_q <= wdata[7:0];
		end
	assign reg2hw_o[72-:8] = soft_reset_key_q;
	assign reg2hw_o[64] = soft_reset_key_qe_q;
	wire hit_scratch0;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_SCRATCH0_OFFSET = 8'h20;
	assign hit_scratch0 = addr == sysctrl_reg_pkg_SYSCTRL_SCRATCH0_OFFSET;
	wire we_scratch0;
	assign we_scratch0 = wr_ok & hit_scratch0;
	reg [31:0] scratch0_data_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			scratch0_data_q <= 32'h00000000;
		else if (we_scratch0)
			scratch0_data_q <= wdata[31:0];
	assign reg2hw_o[63-:32] = scratch0_data_q;
	wire hit_scratch1;
	localparam [7:0] sysctrl_reg_pkg_SYSCTRL_SCRATCH1_OFFSET = 8'h24;
	assign hit_scratch1 = addr == sysctrl_reg_pkg_SYSCTRL_SCRATCH1_OFFSET;
	wire we_scratch1;
	assign we_scratch1 = wr_ok & hit_scratch1;
	reg [31:0] scratch1_data_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			scratch1_data_q <= 32'h00000000;
		else if (we_scratch1)
			scratch1_data_q <= wdata[31:0];
	assign reg2hw_o[31-:32] = scratch1_data_q;
	assign addr_hit = (((((((hit_id | hit_version) | hit_target) | hit_clk_status) | hit_boot_mode) | hit_reset_cause) | hit_soft_reset) | hit_scratch0) | hit_scratch1;
	always @(*) begin
		if (_sv2v_0)
			;
		rdata = 1'sb0;
		(* full_case, parallel_case *)
		case (1'b1)
			hit_id: rdata[31:0] = hw2reg_i[74-:32];
			hit_version: begin
				rdata[7:0] = hw2reg_i[42-:8];
				rdata[15:8] = hw2reg_i[34-:8];
				rdata[23:16] = hw2reg_i[26-:8];
			end
			hit_target: begin
				rdata[0] = hw2reg_i[18];
				rdata[8] = hw2reg_i[17];
				rdata[9] = hw2reg_i[16];
				rdata[10] = hw2reg_i[15];
				rdata[11] = hw2reg_i[14];
				rdata[23:16] = hw2reg_i[13-:8];
			end
			hit_clk_status: rdata[0] = hw2reg_i[5];
			hit_boot_mode: rdata[0] = hw2reg_i[4];
			hit_reset_cause: begin
				rdata[0] = reset_cause_por_q;
				rdata[1] = reset_cause_wdt_q;
				rdata[2] = reset_cause_sw_q;
				rdata[3] = reset_cause_dm_q;
			end
			hit_soft_reset: rdata = 1'sb0;
			hit_scratch0: rdata[31:0] = scratch0_data_q;
			hit_scratch1: rdata[31:0] = scratch1_data_q;
			default: rdata = 1'sb0;
		endcase
	end
	assign apb_rsp_o[33] = 1'b1;
	assign apb_rsp_o[32-:32] = (err ? {32 {1'sb0}} : rdata);
	assign apb_rsp_o[0] = err;
	initial _sv2v_0 = 0;
endmodule
module sysctrl_rstctrl (
	clk_i,
	rst_por_ni,
	rst_req_i,
	rst_sys_no
);
	reg _sv2v_0;
	parameter [31:0] ResetCycles = 16;
	input wire clk_i;
	input wire rst_por_ni;
	input wire rst_req_i;
	output wire rst_sys_no;
	generate
		if ((ResetCycles < 2) || (ResetCycles > 255)) begin : g_bad_reset_cycles
			initial $display("Error [elaboration] /home/chidat/project_sha256_soc/hw/ip/sysctrl/rtl/sysctrl_rstctrl.sv:31:5 - sysctrl_rstctrl.g_bad_reset_cycles\n msg: ", "sysctrl_rstctrl: ResetCycles must be in 2..255");
		end
	endgenerate
	localparam [31:0] CntW = $clog2(ResetCycles + 1);
	function automatic [CntW - 1:0] sv2v_cast_F674F;
		input reg [CntW - 1:0] inp;
		sv2v_cast_F674F = inp;
	endfunction
	localparam [CntW - 1:0] CntInit = sv2v_cast_F674F(ResetCycles);
	reg [CntW - 1:0] cnt_q;
	reg [CntW - 1:0] cnt_d;
	reg sync1_q;
	reg sync1_d;
	reg sync2_q;
	reg sync2_d;
	function automatic signed [CntW - 1:0] sv2v_cast_F674F_signed;
		input reg signed [CntW - 1:0] inp;
		sv2v_cast_F674F_signed = inp;
	endfunction
	always @(*) begin
		if (_sv2v_0)
			;
		cnt_d = cnt_q;
		sync1_d = 1'b0;
		sync2_d = 1'b0;
		if (rst_req_i)
			cnt_d = CntInit;
		else begin
			if (cnt_q != {CntW {1'sb0}})
				cnt_d = cnt_q - sv2v_cast_F674F_signed(1);
			sync1_d = cnt_q == {CntW {1'sb0}};
			sync2_d = sync1_q;
		end
	end
	always @(posedge clk_i or negedge rst_por_ni)
		if (!rst_por_ni) begin
			cnt_q <= CntInit;
			sync1_q <= 1'b0;
			sync2_q <= 1'b0;
		end
		else begin
			cnt_q <= cnt_d;
			sync1_q <= sync1_d;
			sync2_q <= sync2_d;
		end
	assign rst_sys_no = sync2_q;
	initial _sv2v_0 = 0;
endmodule
module sysctrl (
	clk_i,
	rst_por_ni,
	apb_req_i,
	apb_rsp_o,
	wdt_rst_i,
	ndmreset_i,
	pll_locked_i,
	boot_sel_i,
	rst_sys_no
);
	reg _sv2v_0;
	parameter [31:0] SocTarget = 0;
	parameter [31:0] ResetCycles = 16;
	input wire clk_i;
	input wire rst_por_ni;
	localparam [31:0] apb_pkg_AddrWidth = 32;
	localparam [31:0] apb_pkg_DataWidth = 32;
	input wire [73:0] apb_req_i;
	output wire [33:0] apb_rsp_o;
	input wire wdt_rst_i;
	input wire ndmreset_i;
	input wire pll_locked_i;
	input wire boot_sel_i;
	output wire rst_sys_no;
	generate
		if (SocTarget > 1) begin : g_bad_target
			initial $display("Error [elaboration] /home/chidat/project_sha256_soc/hw/ip/sysctrl/rtl/sysctrl.sv:38:5 - sysctrl.g_bad_target\n msg: ", "sysctrl: SocTarget must be 0 (FPGA) or 1 (ASIC)");
		end
	endgenerate
	localparam [31:0] IdValue = 32'h53595343;
	localparam [7:0] VerMajor = 8'd1;
	localparam [7:0] VerMinor = 8'd0;
	localparam [7:0] VerPatch = 8'd0;
	localparam [7:0] SoftResetKey = 8'ha5;
	wire [76:0] reg2hw;
	reg [74:0] hw2reg;
	reg [1:0] pll_sync_q;
	reg [1:0] boot_sync_q;
	always @(posedge clk_i or negedge rst_por_ni)
		if (!rst_por_ni) begin
			pll_sync_q <= 2'b00;
			boot_sync_q <= 2'b00;
		end
		else begin
			pll_sync_q <= {pll_sync_q[0], pll_locked_i};
			boot_sync_q <= {boot_sync_q[0], boot_sel_i};
		end
	wire sw_rst_req;
	assign sw_rst_req = reg2hw[64] && (reg2hw[72-:8] == SoftResetKey);
	wire rst_req;
	assign rst_req = (wdt_rst_i | ndmreset_i) | sw_rst_req;
	function automatic [0:0] sv2v_cast_1;
		input reg [0:0] inp;
		sv2v_cast_1 = inp;
	endfunction
	function automatic [7:0] sv2v_cast_8;
		input reg [7:0] inp;
		sv2v_cast_8 = inp;
	endfunction
	always @(*) begin
		if (_sv2v_0)
			;
		hw2reg = 1'sb0;
		hw2reg[74-:32] = IdValue;
		hw2reg[42-:8] = VerPatch;
		hw2reg[34-:8] = VerMinor;
		hw2reg[26-:8] = VerMajor;
		hw2reg[18] = sv2v_cast_1(SocTarget);
		hw2reg[17] = 1'b1;
		hw2reg[16] = 1'b1;
		hw2reg[15] = 1'b1;
		hw2reg[14] = 1'b1;
		hw2reg[13-:8] = sv2v_cast_8(ResetCycles);
		hw2reg[5] = pll_sync_q[1];
		hw2reg[4] = boot_sync_q[1];
		hw2reg[3] = 1'b0;
		hw2reg[2] = wdt_rst_i;
		hw2reg[1] = sw_rst_req;
		hw2reg[0] = ndmreset_i;
	end
	sysctrl_reg_top u_reg_top(
		.apb_rsp_o(apb_rsp_o),
		.reg2hw_o(reg2hw),
		.clk_i(clk_i),
		.rst_ni(rst_por_ni),
		.apb_req_i(apb_req_i),
		.hw2reg_i(hw2reg)
	);
	sysctrl_rstctrl #(.ResetCycles(ResetCycles)) u_rstctrl(
		.rst_sys_no(rst_sys_no),
		.clk_i(clk_i),
		.rst_por_ni(rst_por_ni),
		.rst_req_i(rst_req)
	);
	initial _sv2v_0 = 0;
endmodule
