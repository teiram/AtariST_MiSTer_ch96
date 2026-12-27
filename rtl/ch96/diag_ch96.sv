`timescale 1ns/1ps

// diag_ch96 -- board diagnostics of the port, eight 64-bit rows for hex_overlay (revision AtariST_ch96_diag, macro ST_DIAG).
//   row 0  PSRAM calibration status (psram_cal3: [9:0] eye, [32:30] C, [39:33] S, [49:40] margin, 50 done, 52 fail)
//   row 1  flags, bus address now (24 bits), bus cycles (32 bits)
//          flags: 7 PSRAM ready, 6 core reset, 5 CPU reset output, 4 bus error seen, 3 AS, 2 DTACK, 1 ROM, 0 ROM waiting
//   row 2  the first four words read after reset (TOS: 602E, version, 00E0/00FC, 0030)
//   row 3  words uploaded (32 bits), sum of the uploaded words (32 bits)
//   row 4  RAM check: words written (16), reads compared (16), wrong (16), longest ROM wait in clk_32 (16)
//   row 5  first wrong read: address (24), written (16), read (16), number of the compare (8)
//   row 6  first exception (vector 2..4 read): vector address (16), the two bus addresses before it (24 each)
//   row 7  last palette 0 write (16), shifter mode writes (8), video base high/mid writes (16), IRQ acks (8), ROM reads (16)
module diag_ch96 (
	input  wire        clk,
	input  wire        psram_ready, reset, cpu_rst_n, berr_n, as_n, rw, uds_n, lds_n, dtack_n, rom_n, rom_nrdy, ram_n, cpu_bus, iack,
	input  wire [23:1] addr,
	input  wire [15:0] din, dout,
	input  wire        up_wr,
	input  wire [15:0] up_data,
	output wire [63:0] row1, row2, row3, row4, row5, row6, row7
);
	reg        as_d = 1, rw_d = 1, rom_d = 1, ram_d = 1, cb_d = 0, full = 0, wd = 0, iack_d = 0;
	reg [23:1] a_d = 0, a1 = 0, a2 = 0;
	reg [15:0] di_d = 0, do_d = 0;
	reg [31:0] cyc = 0, upn = 0, ups = 0;
	reg [63:0] vec = 0; reg [2:0] nvec = 0;
	reg        berr = 0;
	reg [15:0] nw = 0, nr = 0, ne = 0, wmax = 0, wcur = 0, pal = 0, base = 0, nrom = 0;
	reg  [7:0] shm = 0, irq = 0;
	reg [63:0] err = 0, exc = 0;

	reg [39:0] m [0:63];                                  // {valid, address, data} of the last full-word write per line
	reg [39:0] mq = 0;
	integer i; initial for (i = 0; i < 64; i = i + 1) m[i] = 0;

	reg cmp = 0; reg [23:1] ca = 0; reg [15:0] cd = 0; reg inv = 0, st = 0;
	always @(posedge clk) begin
		as_d <= as_n; iack_d <= iack;
		if (~as_n) begin
			a_d <= addr; rw_d <= rw; rom_d <= rom_n; ram_d <= ram_n; cb_d <= cpu_bus; di_d <= din; do_d <= dout;
			full <= ~uds_n & ~lds_n; wd <= ~uds_n | ~lds_n;
		end
		if (up_wr) begin upn <= upn + 1'd1; ups <= ups + up_data; end
		if (iack & ~iack_d) irq <= irq + 1'd1;
		if (rom_nrdy & ~as_n) begin wcur <= wcur + 1'd1; if (wcur >= wmax) wmax <= wcur + 1'd1; end else wcur <= 0;

		mq <= m[a_d[6:1]];
		cmp <= 0; st <= 0; inv <= 0;
		if (~as_d & as_n & ~reset) begin                  // a bus cycle has ended
			cyc <= cyc + 1'd1;
			if (rw_d & nvec != 4) begin vec <= {vec[47:0], di_d}; nvec <= nvec + 1'd1; end
			if (rw_d & ~rom_d) nrom <= nrom + 1'd1;
			a1 <= a_d; a2 <= a1;
			if (rw_d & cb_d & a_d[23:5] == 0 & a_d[4:1] >= 4 & a_d[4:1] < 10 & exc == 0) exc <= {3'd0, a_d[12:1], 1'b0, a1, 1'b0, a2, 1'b0};
			if (~ram_d & cb_d) begin ca <= a_d; cd <= rw_d ? di_d : do_d; cmp <= rw_d & full; st <= ~rw_d & full; inv <= ~rw_d & ~full; end
			if (~ram_d & ~cb_d & ~rw_d) begin ca <= a_d; inv <= 1; end
			if (~rw_d & a_d == 23'h7FC120) pal <= do_d;                      // $FF8240
			if (~rw_d & a_d == 23'h7FC130) shm <= do_d[15:8];                // $FF8260
			if (~rw_d & a_d == 23'h7FC100) base[15:8] <= do_d[7:0];          // $FF8201
			if (~rw_d & a_d == 23'h7FC101) base[7:0] <= do_d[7:0];           // $FF8203
		end
		if (st) begin m[ca[6:1]] <= {1'b1, ca, cd}; nw <= nw + 1'd1; end
		if (inv) m[ca[6:1]] <= 0;
		if (cmp & mq[39] & mq[38:16] == ca) begin
			nr <= nr + 1'd1;
			if (mq[15:0] != cd) begin ne <= ne + 1'd1; if (ne == 0) err <= {ca, 1'b0, mq[15:0], cd, nr[7:0]}; end
		end
		if (~berr_n & ~as_n) berr <= 1;
		if (reset) begin nvec <= 0; vec <= 0; exc <= 0; cyc <= 0; berr <= 0; end
	end

	assign row1 = {psram_ready, reset, cpu_rst_n, berr, as_n, dtack_n, ~rom_n, rom_nrdy, addr, 1'b0, cyc};
	assign row2 = vec;
	assign row3 = {upn, ups};
	assign row4 = {nw, nr, ne, wmax};
	assign row5 = err;
	assign row6 = exc;
	assign row7 = {pal, shm, base, irq, nrom};
endmodule
