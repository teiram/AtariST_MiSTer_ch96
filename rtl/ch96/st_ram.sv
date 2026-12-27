`timescale 1ns/1ps

// st_ram -- the ST's RAM (and the Viking card's) on the lockstep PSRAM pair.
//
// The bus of the MCU has two fixed RAM slots per 500 ns, one for the CPU, blitter and DMA and one for
// video and sound; RAS falls at the start of each. clk_ram = 4 x clk_32, same PLL. `cnt` numbers the
// clk_ram edges from the clk_32 edge E0 that raises mhz8_en1, one clk_32 before RAS can fall:
//   edge 3   a read, from the MCU's look-ahead (pk_*, final during that clk_32)
//   edge 7   a write (its data and lanes exist only once RAS is low), also the uploads
// A read must be there 24 clk_ram after RAS (edge 28), when the shifter's latch closes: measured with
// rtl/ch96/sim, +dram=. The word is registered at edge 23 (C <= 1) .. 25 (C = 4).

module st_ram (
	input  wire        clk_ram,
	input  wire        clk_cap,
	input  wire        clk_50,           // scanclk of the PLL
	input  wire        locked,
	output wire        ready,            // calibrated (clk_ram domain)
	output wire        cal_fail,
	output wire [63:0] cal_status,

	input  wire        mhz8_en1,
	input  wire        pk_rd,            // the coming slot is a read of
	input  wire        pk_vik,           //   ... four words, for the Viking card
	input  wire [23:1] pk_addr,
	input  wire        wr,               // the current slot is a write
	input  wire [23:1] wr_addr,
	input  wire  [1:0] wr_ds,
	input  wire [15:0] wr_data,
	output reg  [15:0] dout = 16'd0,
	output reg  [63:0] dout64 = 64'd0,   // Viking bursts only

	output wire        phase_en, updn,
	output wire  [4:0] cntsel,
	input  wire        phase_done,

	output wire        ce1_n, ce2_n,
	output wire  [3:0] sio1_out, sio1_oe, sio2_out, sio2_oe,
	input  wire  [3:0] sio1_in, sio2_in
);
`ifdef ST_SIM
	localparam integer PWRUP = 2000, RSTC = 400, MID = 20, WORDS = 4, PASSES = 1;
`else
	localparam integer PWRUP = 40000, RSTC = 4000, MID = 100, WORDS = 16, PASSES = 4;
`endif

	// ---- requests
	reg        en_d = 1'b0;
	reg  [3:0] cnt = 4'd15;
	always @(posedge clk_ram) begin
		en_d <= mhz8_en1;
		cnt  <= (mhz8_en1 & ~en_d) ? 4'd1 : (&cnt) ? cnt : cnt + 1'd1;
	end
	wire       s_rd = (cnt == 4'd2) & pk_rd;
	wire       s_wr = (cnt == 4'd6) & wr;

	reg        pend = 1'b0, p_rd = 1'b0, p_vik = 1'b0, a_vik = 1'b0;
	reg [23:1] m_addr = 23'd0;
	reg  [1:0] m_be = 2'd0;
	reg [15:0] m_din = 16'd0;
	wire       m_ready, m_qvalid;
	wire [1:0] m_qidx;
	wire [15:0] m_q;
	wire       take = pend & m_ready;
	reg        overrun = 1'b0;               // a request came while one was waiting: simulation only
	always @(posedge clk_ram) begin
		if (take) begin pend <= 1'b0; if (p_rd) a_vik <= p_vik; end
		if (s_rd | s_wr) begin
			pend   <= 1'b1;
			if (pend & ~take) overrun <= 1'b1;
			p_rd   <= s_rd;
			p_vik  <= s_rd & pk_vik;
			m_addr <= s_rd ? pk_addr : wr_addr;
			m_be   <= wr_ds;
			m_din  <= wr_data;
		end
		if (~ready) begin pend <= 1'b0; overrun <= 1'b0; end
	end
	always @(posedge clk_ram) if (m_qvalid) begin
		if (a_vik) case (m_qidx)
			2'd0: dout64[15:0]  <= m_q;
			2'd1: dout64[31:16] <= m_q;
			2'd2: dout64[47:32] <= m_q;
			2'd3: dout64[63:48] <= m_q;
		endcase
		if (~a_vik | m_qidx == 2'd0) dout <= m_q;      // the stock SDRAM port gives the first word of a burst here too
	end

	// ---- init while unlocked, and again after a calibration without a common eye
	reg  [2:0] lk = 3'b000;
	always @(posedge clk_ram or negedge locked) if (!locked) lk <= 3'b000; else lk <= {lk[1:0], 1'b1};
	wire       cal_done, cal_bad, cal_busy;
	reg  [3:0] retries = 4'd0;
	reg  [7:0] rtime = 8'd0;
	always @(posedge clk_ram) begin
		if (!lk[2]) begin retries <= 4'd0; rtime <= 8'd0; end
		else if (rtime != 0) rtime <= rtime - 1'd1;
		else if (cal_done & cal_bad & ~&retries) begin retries <= retries + 1'd1; rtime <= 8'd255; end
	end
	reg init = 1'b1;
	always @(posedge clk_ram) init <= ~lk[2] | (rtime != 0);
	assign ready    = cal_done & ~cal_bad & ~init;
	assign cal_fail = cal_done & cal_bad & (&retries);

	wire [22:0] cal_addr;
	wire  [1:0] cal_wtbt;
	wire [15:0] cal_din, cal_dout1, cal_dout2;
	wire        cal_rd1, cal_we1, cal_rd2, cal_we2, cal_ready1, cal_ready2;
	wire  [2:0] cap_c;

	psram_pair #(.PWRUP_CYCLES(PWRUP), .RST_CYCLES(RSTC), .MID_CYCLES(MID)) pair (
		.clk(clk_ram), .clk_cap(clk_cap), .init(init), .cap_sel(cap_c),
		.rd(take & p_rd), .we(take & ~p_rd), .len(p_vik ? 2'd2 : 2'd0), .addr(m_addr), .be(m_be), .din({m_din, 16'd0}),
		.ready(m_ready), .q(m_q), .qvalid(m_qvalid), .qidx(m_qidx),
		.cal_busy(cal_busy), .cal_addr(cal_addr), .cal_wtbt(cal_wtbt), .cal_din(cal_din),
		.cal_rd1(cal_rd1), .cal_we1(cal_we1), .cal_rd2(cal_rd2), .cal_we2(cal_we2),
		.cal_ready1(cal_ready1), .cal_ready2(cal_ready2), .cal_dout1(cal_dout1), .cal_dout2(cal_dout2),
		.ce1_n(ce1_n), .sio1_out(sio1_out), .sio1_oe(sio1_oe), .sio1_in(sio1_in),
		.ce2_n(ce2_n), .sio2_out(sio2_out), .sio2_oe(sio2_oe), .sio2_in(sio2_in)
	);

	wire dps_req_tgl, dps_req_up, dps_done_tgl, dps_err;
	// scratch area: byte $7E0000 of each chip = CPU address $FC0000, never RAM
	psram_cal3 #(.CHIPS(2), .BASE_ADDR(23'h7E0000), .N_WORDS(WORDS), .PASSES(PASSES), .S(24)) cal (
		.clk(clk_ram), .rst_n(~init), .recal(1'b0),
		.ready1(cal_ready1), .dout1(cal_dout1), .rd1(cal_rd1), .we1(cal_we1),
		.ready2(cal_ready2), .dout2(cal_dout2), .rd2(cal_rd2), .we2(cal_we2),
		.addr(cal_addr), .wtbt(cal_wtbt), .din(cal_din), .cap_c(cap_c),
		.dps_req_tgl(dps_req_tgl), .dps_req_up(dps_req_up), .dps_done_tgl(dps_done_tgl), .dps_err(dps_err), .clk_det(1'b0),
		.busy(cal_busy), .done(cal_done), .fail(cal_bad),
		.eye_len(), .len1(), .len2(), .c_star(), .s_star(), .margin(), .det_tog(), .status(cal_status)
	);
	psram_dps #(.CNTSEL(5'd2), .DIR_UP(1'b1)) dps (
		.scanclk(clk_50), .rst_n(~init),
		.req_tgl(dps_req_tgl), .req_up(dps_req_up), .done_tgl(dps_done_tgl), .err(dps_err),
		.phase_en(phase_en), .updn(updn), .cntsel(cntsel), .phase_done(phase_done)
	);
endmodule
