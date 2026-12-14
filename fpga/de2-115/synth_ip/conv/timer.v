module timer_reg_top (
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
	output wire [190:0] reg2hw_o;
	input wire [112:0] hw2reg_i;
	localparam [31:0] timer_reg_pkg_TIMER_ADDR_WIDTH = 7;
	wire [6:0] addr;
	wire [31:0] wdata;
	reg [31:0] rdata;
	wire access;
	wire full_strb;
	wire addr_hit;
	wire err;
	wire wr_ok;
	wire rd_ok;
	assign addr = apb_req_i[45:39];
	assign wdata = apb_req_i[38-:32];
	assign access = apb_req_i[73] & apb_req_i[72];
	assign full_strb = apb_req_i[6-:4] == 4'b1111;
	assign err = access & (~addr_hit | (apb_req_i[71] & ~full_strb));
	assign wr_ok = (access & apb_req_i[71]) & ~err;
	assign rd_ok = (access & ~apb_req_i[71]) & ~err;
	wire unused_apb;
	assign unused_apb = ^apb_req_i;
	wire hit_prescale;
	localparam [6:0] timer_reg_pkg_TIMER_PRESCALE_OFFSET = 7'h00;
	assign hit_prescale = addr == timer_reg_pkg_TIMER_PRESCALE_OFFSET;
	wire we_prescale;
	assign we_prescale = wr_ok & hit_prescale;
	reg [15:0] prescale_div_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			prescale_div_q <= 16'h0000;
		else if (we_prescale)
			prescale_div_q <= wdata[15:0];
	assign reg2hw_o[190-:16] = prescale_div_q;
	wire hit_intr_state;
	localparam [6:0] timer_reg_pkg_TIMER_INTR_STATE_OFFSET = 7'h04;
	assign hit_intr_state = addr == timer_reg_pkg_TIMER_INTR_STATE_OFFSET;
	wire we_intr_state;
	assign we_intr_state = wr_ok & hit_intr_state;
	reg intr_state_timer0_q;
	wire intr_state_timer0_d;
	wire intr_state_timer0_clr;
	assign intr_state_timer0_clr = {we_intr_state} & wdata[0];
	assign intr_state_timer0_d = (intr_state_timer0_q & ~intr_state_timer0_clr) | hw2reg_i[112];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_timer0_q <= 1'h0;
		else
			intr_state_timer0_q <= intr_state_timer0_d;
	assign reg2hw_o[174] = intr_state_timer0_q;
	reg intr_state_timer1_q;
	wire intr_state_timer1_d;
	wire intr_state_timer1_clr;
	assign intr_state_timer1_clr = {we_intr_state} & wdata[1];
	assign intr_state_timer1_d = (intr_state_timer1_q & ~intr_state_timer1_clr) | hw2reg_i[111];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_timer1_q <= 1'h0;
		else
			intr_state_timer1_q <= intr_state_timer1_d;
	assign reg2hw_o[173] = intr_state_timer1_q;
	reg intr_state_wdt_bark_q;
	wire intr_state_wdt_bark_d;
	wire intr_state_wdt_bark_clr;
	assign intr_state_wdt_bark_clr = {we_intr_state} & wdata[2];
	assign intr_state_wdt_bark_d = (intr_state_wdt_bark_q & ~intr_state_wdt_bark_clr) | hw2reg_i[110];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_wdt_bark_q <= 1'h0;
		else
			intr_state_wdt_bark_q <= intr_state_wdt_bark_d;
	assign reg2hw_o[172] = intr_state_wdt_bark_q;
	reg intr_state_wdt_badpet_q;
	wire intr_state_wdt_badpet_d;
	wire intr_state_wdt_badpet_clr;
	assign intr_state_wdt_badpet_clr = {we_intr_state} & wdata[3];
	assign intr_state_wdt_badpet_d = (intr_state_wdt_badpet_q & ~intr_state_wdt_badpet_clr) | hw2reg_i[109];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_state_wdt_badpet_q <= 1'h0;
		else
			intr_state_wdt_badpet_q <= intr_state_wdt_badpet_d;
	assign reg2hw_o[171] = intr_state_wdt_badpet_q;
	wire hit_intr_enable;
	localparam [6:0] timer_reg_pkg_TIMER_INTR_ENABLE_OFFSET = 7'h08;
	assign hit_intr_enable = addr == timer_reg_pkg_TIMER_INTR_ENABLE_OFFSET;
	wire we_intr_enable;
	assign we_intr_enable = wr_ok & hit_intr_enable;
	reg intr_enable_timer0_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_timer0_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_timer0_q <= wdata[0];
	assign reg2hw_o[170] = intr_enable_timer0_q;
	reg intr_enable_timer1_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_timer1_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_timer1_q <= wdata[1];
	assign reg2hw_o[169] = intr_enable_timer1_q;
	reg intr_enable_wdt_bark_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_wdt_bark_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_wdt_bark_q <= wdata[2];
	assign reg2hw_o[168] = intr_enable_wdt_bark_q;
	reg intr_enable_wdt_badpet_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			intr_enable_wdt_badpet_q <= 1'h0;
		else if (we_intr_enable)
			intr_enable_wdt_badpet_q <= wdata[3];
	assign reg2hw_o[167] = intr_enable_wdt_badpet_q;
	wire hit_timer0_ctrl;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER0_CTRL_OFFSET = 7'h10;
	assign hit_timer0_ctrl = addr == timer_reg_pkg_TIMER_TIMER0_CTRL_OFFSET;
	wire we_timer0_ctrl;
	assign we_timer0_ctrl = wr_ok & hit_timer0_ctrl;
	reg timer0_ctrl_en_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer0_ctrl_en_q <= 1'h0;
		else if (we_timer0_ctrl)
			timer0_ctrl_en_q <= wdata[0];
	assign reg2hw_o[166] = timer0_ctrl_en_q;
	reg timer0_ctrl_periodic_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer0_ctrl_periodic_q <= 1'h0;
		else if (we_timer0_ctrl)
			timer0_ctrl_periodic_q <= wdata[1];
	assign reg2hw_o[165] = timer0_ctrl_periodic_q;
	wire hit_timer0_cmp;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER0_CMP_OFFSET = 7'h14;
	assign hit_timer0_cmp = addr == timer_reg_pkg_TIMER_TIMER0_CMP_OFFSET;
	wire we_timer0_cmp;
	assign we_timer0_cmp = wr_ok & hit_timer0_cmp;
	reg [31:0] timer0_cmp_cmp_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer0_cmp_cmp_q <= 32'hffffffff;
		else if (we_timer0_cmp)
			timer0_cmp_cmp_q <= wdata[31:0];
	assign reg2hw_o[164-:32] = timer0_cmp_cmp_q;
	wire hit_timer0_count;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER0_COUNT_OFFSET = 7'h18;
	assign hit_timer0_count = addr == timer_reg_pkg_TIMER_TIMER0_COUNT_OFFSET;
	wire hit_timer1_ctrl;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER1_CTRL_OFFSET = 7'h20;
	assign hit_timer1_ctrl = addr == timer_reg_pkg_TIMER_TIMER1_CTRL_OFFSET;
	wire we_timer1_ctrl;
	assign we_timer1_ctrl = wr_ok & hit_timer1_ctrl;
	reg timer1_ctrl_en_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer1_ctrl_en_q <= 1'h0;
		else if (we_timer1_ctrl)
			timer1_ctrl_en_q <= wdata[0];
	assign reg2hw_o[132] = timer1_ctrl_en_q;
	reg timer1_ctrl_periodic_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer1_ctrl_periodic_q <= 1'h0;
		else if (we_timer1_ctrl)
			timer1_ctrl_periodic_q <= wdata[1];
	assign reg2hw_o[131] = timer1_ctrl_periodic_q;
	wire hit_timer1_cmp;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER1_CMP_OFFSET = 7'h24;
	assign hit_timer1_cmp = addr == timer_reg_pkg_TIMER_TIMER1_CMP_OFFSET;
	wire we_timer1_cmp;
	assign we_timer1_cmp = wr_ok & hit_timer1_cmp;
	reg [31:0] timer1_cmp_cmp_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			timer1_cmp_cmp_q <= 32'hffffffff;
		else if (we_timer1_cmp)
			timer1_cmp_cmp_q <= wdata[31:0];
	assign reg2hw_o[130-:32] = timer1_cmp_cmp_q;
	wire hit_timer1_count;
	localparam [6:0] timer_reg_pkg_TIMER_TIMER1_COUNT_OFFSET = 7'h28;
	assign hit_timer1_count = addr == timer_reg_pkg_TIMER_TIMER1_COUNT_OFFSET;
	wire hit_wdt_ctrl;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_CTRL_OFFSET = 7'h30;
	assign hit_wdt_ctrl = addr == timer_reg_pkg_TIMER_WDT_CTRL_OFFSET;
	wire we_wdt_ctrl;
	assign we_wdt_ctrl = wr_ok & hit_wdt_ctrl;
	reg wdt_ctrl_en_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			wdt_ctrl_en_q <= 1'h0;
		else if (we_wdt_ctrl)
			wdt_ctrl_en_q <= wdata[0];
	assign reg2hw_o[98] = wdt_ctrl_en_q;
	reg wdt_ctrl_lock_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			wdt_ctrl_lock_q <= 1'h0;
		else if (we_wdt_ctrl)
			wdt_ctrl_lock_q <= wdata[1];
	assign reg2hw_o[97] = wdt_ctrl_lock_q;
	wire hit_wdt_bark;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_BARK_OFFSET = 7'h34;
	assign hit_wdt_bark = addr == timer_reg_pkg_TIMER_WDT_BARK_OFFSET;
	wire we_wdt_bark;
	assign we_wdt_bark = wr_ok & hit_wdt_bark;
	reg [31:0] wdt_bark_bark_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			wdt_bark_bark_q <= 32'h7fffffff;
		else if (we_wdt_bark)
			wdt_bark_bark_q <= wdata[31:0];
	assign reg2hw_o[96-:32] = wdt_bark_bark_q;
	wire hit_wdt_bite;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_BITE_OFFSET = 7'h38;
	assign hit_wdt_bite = addr == timer_reg_pkg_TIMER_WDT_BITE_OFFSET;
	wire we_wdt_bite;
	assign we_wdt_bite = wr_ok & hit_wdt_bite;
	reg [31:0] wdt_bite_bite_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			wdt_bite_bite_q <= 32'hffffffff;
		else if (we_wdt_bite)
			wdt_bite_bite_q <= wdata[31:0];
	assign reg2hw_o[64-:32] = wdt_bite_bite_q;
	wire hit_wdt_count;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_COUNT_OFFSET = 7'h3c;
	assign hit_wdt_count = addr == timer_reg_pkg_TIMER_WDT_COUNT_OFFSET;
	wire hit_wdt_pet;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_PET_OFFSET = 7'h40;
	assign hit_wdt_pet = addr == timer_reg_pkg_TIMER_WDT_PET_OFFSET;
	wire we_wdt_pet;
	assign we_wdt_pet = wr_ok & hit_wdt_pet;
	reg [31:0] wdt_pet_magic_q;
	reg wdt_pet_magic_qe_q;
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			wdt_pet_magic_q <= 32'h00000000;
			wdt_pet_magic_qe_q <= 1'b0;
		end
		else begin
			wdt_pet_magic_qe_q <= we_wdt_pet;
			if (we_wdt_pet)
				wdt_pet_magic_q <= wdata[31:0];
		end
	assign reg2hw_o[32-:32] = wdt_pet_magic_q;
	assign reg2hw_o[0] = wdt_pet_magic_qe_q;
	wire hit_wdt_badpet;
	localparam [6:0] timer_reg_pkg_TIMER_WDT_BADPET_OFFSET = 7'h44;
	assign hit_wdt_badpet = addr == timer_reg_pkg_TIMER_WDT_BADPET_OFFSET;
	assign addr_hit = (((((((((((((hit_prescale | hit_intr_state) | hit_intr_enable) | hit_timer0_ctrl) | hit_timer0_cmp) | hit_timer0_count) | hit_timer1_ctrl) | hit_timer1_cmp) | hit_timer1_count) | hit_wdt_ctrl) | hit_wdt_bark) | hit_wdt_bite) | hit_wdt_count) | hit_wdt_pet) | hit_wdt_badpet;
	always @(*) begin
		if (_sv2v_0)
			;
		rdata = 1'sb0;
		(* full_case, parallel_case *)
		case (1'b1)
			hit_prescale: rdata[15:0] = prescale_div_q;
			hit_intr_state: begin
				rdata[0] = intr_state_timer0_q;
				rdata[1] = intr_state_timer1_q;
				rdata[2] = intr_state_wdt_bark_q;
				rdata[3] = intr_state_wdt_badpet_q;
			end
			hit_intr_enable: begin
				rdata[0] = intr_enable_timer0_q;
				rdata[1] = intr_enable_timer1_q;
				rdata[2] = intr_enable_wdt_bark_q;
				rdata[3] = intr_enable_wdt_badpet_q;
			end
			hit_timer0_ctrl: begin
				rdata[0] = timer0_ctrl_en_q;
				rdata[1] = timer0_ctrl_periodic_q;
				rdata[8] = hw2reg_i[108];
			end
			hit_timer0_cmp: rdata[31:0] = timer0_cmp_cmp_q;
			hit_timer0_count: rdata[31:0] = hw2reg_i[107-:32];
			hit_timer1_ctrl: begin
				rdata[0] = timer1_ctrl_en_q;
				rdata[1] = timer1_ctrl_periodic_q;
				rdata[8] = hw2reg_i[75];
			end
			hit_timer1_cmp: rdata[31:0] = timer1_cmp_cmp_q;
			hit_timer1_count: rdata[31:0] = hw2reg_i[74-:32];
			hit_wdt_ctrl: begin
				rdata[0] = wdt_ctrl_en_q;
				rdata[1] = wdt_ctrl_lock_q;
				rdata[8] = hw2reg_i[42];
				rdata[9] = hw2reg_i[41];
				rdata[10] = hw2reg_i[40];
			end
			hit_wdt_bark: rdata[31:0] = wdt_bark_bark_q;
			hit_wdt_bite: rdata[31:0] = wdt_bite_bite_q;
			hit_wdt_count: rdata[31:0] = hw2reg_i[39-:32];
			hit_wdt_pet: rdata = 1'sb0;
			hit_wdt_badpet: rdata[7:0] = hw2reg_i[7-:8];
			default: rdata = 1'sb0;
		endcase
	end
	assign apb_rsp_o[33] = 1'b1;
	assign apb_rsp_o[32-:32] = (err ? {32 {1'sb0}} : rdata);
	assign apb_rsp_o[0] = err;
	initial _sv2v_0 = 0;
endmodule
module timer_chan (
	clk_i,
	rst_ni,
	tick_i,
	en_i,
	periodic_i,
	cmp_i,
	count_o,
	done_o,
	hit_o
);
	reg _sv2v_0;
	input wire clk_i;
	input wire rst_ni;
	input wire tick_i;
	input wire en_i;
	input wire periodic_i;
	input wire [31:0] cmp_i;
	output wire [31:0] count_o;
	output wire done_o;
	output wire hit_o;
	reg [31:0] count_q;
	reg [31:0] count_d;
	reg done_q;
	reg done_d;
	wire [31:0] nxt;
	wire reached;
	assign nxt = count_q + 32'd1;
	assign reached = nxt >= cmp_i;
	assign hit_o = ((en_i & tick_i) & ~done_q) & reached;
	always @(*) begin
		if (_sv2v_0)
			;
		count_d = count_q;
		done_d = done_q;
		if (!en_i) begin
			count_d = 1'sb0;
			done_d = 1'b0;
		end
		else if (tick_i && !done_q) begin
			if (reached && periodic_i)
				count_d = 1'sb0;
			else begin
				count_d = nxt;
				if (reached)
					done_d = 1'b1;
			end
		end
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			count_q <= 1'sb0;
			done_q <= 1'b0;
		end
		else begin
			count_q <= count_d;
			done_q <= done_d;
		end
	assign count_o = count_q;
	assign done_o = done_q;
	initial _sv2v_0 = 0;
endmodule
module timer_wdt (
	clk_i,
	rst_ni,
	tick_i,
	pause_i,
	en_i,
	lock_i,
	bark_i,
	bite_i,
	pet_qe_i,
	pet_val_i,
	count_o,
	active_o,
	locked_o,
	cfg_err_o,
	badpet_cnt_o,
	bark_evt_o,
	badpet_evt_o,
	rst_o
);
	reg _sv2v_0;
	input wire clk_i;
	input wire rst_ni;
	input wire tick_i;
	input wire pause_i;
	input wire en_i;
	input wire lock_i;
	input wire [31:0] bark_i;
	input wire [31:0] bite_i;
	input wire pet_qe_i;
	input wire [31:0] pet_val_i;
	output wire [31:0] count_o;
	output wire active_o;
	output wire locked_o;
	output wire cfg_err_o;
	output wire [7:0] badpet_cnt_o;
	output wire bark_evt_o;
	output wire badpet_evt_o;
	output wire rst_o;
	localparam [31:0] PetMagic = 32'h50455421;
	reg [31:0] count_q;
	reg [31:0] count_d;
	reg bark_seen_q;
	reg bark_seen_d;
	reg rst_q;
	reg rst_d;
	reg lock_q;
	reg en_lat_q;
	reg [7:0] badpet_q;
	wire [31:0] nxt;
	wire cfg_ok;
	wire pet_good;
	wire run;
	assign active_o = (lock_q ? en_lat_q : en_i);
	assign cfg_ok = (bark_i != 32'd0) && (bark_i < bite_i);
	assign cfg_err_o = ~cfg_ok;
	assign pet_good = pet_qe_i && (pet_val_i == PetMagic);
	assign nxt = count_q + 32'd1;
	assign run = ((tick_i && cfg_ok) && !pause_i) && !rst_q;
	assign bark_evt_o = (((active_o && !pet_good) && run) && !bark_seen_q) && (nxt >= bark_i);
	assign badpet_evt_o = pet_qe_i && (pet_val_i != PetMagic);
	always @(*) begin
		if (_sv2v_0)
			;
		count_d = count_q;
		bark_seen_d = bark_seen_q;
		rst_d = rst_q;
		if (!active_o) begin
			count_d = 1'sb0;
			bark_seen_d = 1'b0;
		end
		else if (pet_good && !rst_q) begin
			count_d = 1'sb0;
			bark_seen_d = 1'b0;
		end
		else if (run) begin
			count_d = nxt;
			if (nxt >= bark_i)
				bark_seen_d = 1'b1;
			if (nxt >= bite_i)
				rst_d = 1'b1;
		end
	end
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni) begin
			count_q <= 1'sb0;
			bark_seen_q <= 1'b0;
			rst_q <= 1'b0;
			lock_q <= 1'b0;
			en_lat_q <= 1'b0;
			badpet_q <= 1'sb0;
		end
		else begin
			count_q <= count_d;
			bark_seen_q <= bark_seen_d;
			rst_q <= rst_d;
			lock_q <= lock_q | (lock_i & active_o);
			en_lat_q <= active_o;
			if (badpet_evt_o && (badpet_q != 8'hff))
				badpet_q <= badpet_q + 8'd1;
		end
	assign count_o = count_q;
	assign locked_o = lock_q;
	assign badpet_cnt_o = badpet_q;
	assign rst_o = rst_q;
	initial _sv2v_0 = 0;
endmodule
module timer (
	clk_i,
	rst_ni,
	apb_req_i,
	apb_rsp_o,
	wdt_pause_i,
	wdt_rst_o,
	irq_o
);
	input wire clk_i;
	input wire rst_ni;
	localparam [31:0] apb_pkg_AddrWidth = 32;
	localparam [31:0] apb_pkg_DataWidth = 32;
	input wire [73:0] apb_req_i;
	output wire [33:0] apb_rsp_o;
	input wire wdt_pause_i;
	output wire wdt_rst_o;
	output wire irq_o;
	wire [190:0] reg2hw;
	wire [112:0] hw2reg;
	timer_reg_top u_reg_top(
		.apb_rsp_o(apb_rsp_o),
		.reg2hw_o(reg2hw),
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.apb_req_i(apb_req_i),
		.hw2reg_i(hw2reg)
	);
	reg [15:0] pre_q;
	wire tick;
	assign tick = pre_q >= reg2hw[190-:16];
	always @(posedge clk_i or negedge rst_ni)
		if (!rst_ni)
			pre_q <= 1'sb0;
		else if (tick)
			pre_q <= 1'sb0;
		else
			pre_q <= pre_q + 16'd1;
	wire hit0;
	wire hit1;
	timer_chan u_chan0(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.tick_i(tick),
		.en_i(reg2hw[166]),
		.periodic_i(reg2hw[165]),
		.cmp_i(reg2hw[164-:32]),
		.count_o(hw2reg[107-:32]),
		.done_o(hw2reg[108]),
		.hit_o(hit0)
	);
	timer_chan u_chan1(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.tick_i(tick),
		.en_i(reg2hw[132]),
		.periodic_i(reg2hw[131]),
		.cmp_i(reg2hw[130-:32]),
		.count_o(hw2reg[74-:32]),
		.done_o(hw2reg[75]),
		.hit_o(hit1)
	);
	wire bark_evt;
	wire badpet_evt;
	timer_wdt u_wdt(
		.clk_i(clk_i),
		.rst_ni(rst_ni),
		.tick_i(tick),
		.pause_i(wdt_pause_i),
		.en_i(reg2hw[98]),
		.lock_i(reg2hw[97]),
		.bark_i(reg2hw[96-:32]),
		.bite_i(reg2hw[64-:32]),
		.pet_qe_i(reg2hw[0]),
		.pet_val_i(reg2hw[32-:32]),
		.count_o(hw2reg[39-:32]),
		.active_o(hw2reg[42]),
		.locked_o(hw2reg[41]),
		.cfg_err_o(hw2reg[40]),
		.badpet_cnt_o(hw2reg[7-:8]),
		.bark_evt_o(bark_evt),
		.badpet_evt_o(badpet_evt),
		.rst_o(wdt_rst_o)
	);
	assign hw2reg[112] = hit0;
	assign hw2reg[111] = hit1;
	assign hw2reg[110] = bark_evt;
	assign hw2reg[109] = badpet_evt;
	assign irq_o = (((reg2hw[174] & reg2hw[170]) | (reg2hw[173] & reg2hw[169])) | (reg2hw[172] & reg2hw[168])) | (reg2hw[171] & reg2hw[167]);
endmodule
