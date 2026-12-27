`timescale 1ns/1ps
// Whole core (AtariST.sv) with a random program as TOS. Build it twice, stock memory and
// MISTER_CHAMELEON96, and compare the printed hashes: equal = the CPU bus, the video and the sound are the same at
// every clk_32 edge.    +rom=<hex> +us=<run time> +status=<hex>
`ifdef MISTER_CHAMELEON96
 `define ROMMEM ddr[(tos192 ? 'h7E0000 : 'h700000) + i]
`else
 `define ROMMEM emu.sdram.mem[(tos192 ? 'h7E0000 : 'h700000) + i]
`endif
module tb;
	// one VCO tick = 1.2987 ns: clk_32 = 24 ticks, clk_ram = 6, clk_96 = 8, clk_2 = 384
	reg clk_32 = 1, clk_96 = 1, clk_ram = 1, clk_2 = 1, clk_cap = 1, clk_50 = 0, locked = 0;
	integer k = 0;
	always begin
		#1.2987 k = (k == 383) ? 0 : k + 1;
		clk_32 = (k % 24) < 12; clk_96 = (k % 8) < 4; clk_ram = (k % 6) < 3; clk_2 = k < 192;
	end
	always #10 clk_50 = ~clk_50;
	real cap = 1.136;                                    // capture phase after clk_ram, ns; one PLL step = VCO/8
	real cap_m;
	task dps(input up); cap = up ? cap + 0.16234 : cap - 0.16234; endtask
	always @(clk_ram) begin cap_m = cap; while (cap_m < 0) cap_m = cap_m + 7.7922; while (cap_m >= 7.7922) cap_m = cap_m - 7.7922; clk_cap <= #(cap_m) clk_ram; end

	reg [63:0] status = 64'h800006;                      // STE, 4 MB
	reg io_dl = 0, io_wr = 0; reg [7:0] io_index = 0; reg [24:0] io_addr = 0; reg [15:0] io_dout = 0; wire io_wait;
	wire [7:0] R, G, B; wire HS, VS, DE, CE, CV; wire [15:0] AL, AR;
	wire ck1, ce1, ck2, ce2; wire [3:0] o1, e1, i1, o2, e2, i2;
	reg clk_aud = 0; always #20.345 clk_aud = ~clk_aud;
	/* verilator lint_off PINMISSING */
	emu emu (.CLK_50M(clk_50), .RESET(1'b0), .CLK_AUDIO(clk_aud), .VGA_R(R), .VGA_G(G), .VGA_B(B), .VGA_HS(HS), .VGA_VS(VS), .VGA_DE(DE), .CE_PIXEL(CE), .CLK_VIDEO(CV),
		.AUDIO_L(AL), .AUDIO_R(AR), .UART_CTS(1'b1), .UART_RXD(1'b1), .UART_DSR(1'b1), .USER_IN(7'h7f), .HDMI_WIDTH(12'd1280), .HDMI_HEIGHT(12'd720)
`ifdef MISTER_CHAMELEON96
		, .PSRAM_SCLK(ck1), .PSRAM_CE_N(ce1), .PSRAM_SIO_OUT(o1), .PSRAM_SIO_OE(e1), .PSRAM_SIO_IN(i1)
		, .DDRAM_CLK(dck), .DDRAM_BUSY(dbusy), .DDRAM_BURSTCNT(dbc), .DDRAM_ADDR(da), .DDRAM_DOUT(dq), .DDRAM_DOUT_READY(dv), .DDRAM_RD(drd), .DDRAM_WE(dwr), .DDRAM_DIN(dd), .DDRAM_BE(dbe)
		, .PSRAM2_SCLK(ck2), .PSRAM2_CE_N(ce2), .PSRAM2_SIO_OUT(o2), .PSRAM2_SIO_OE(e2), .PSRAM2_SIO_IN(i2)
`endif
	);
`ifdef MISTER_CHAMELEON96
	// DDR3: one request at a time, latency LAT0 + 0..LATR clk_96, one in 32 +100 (refresh, scaler)
	wire dck, drd, dwr; wire [7:0] dbc, dbe; wire [28:0] da; wire [63:0] dd; reg [63:0] dq = 0; reg dv = 0, dbusy = 0;
	reg [15:0] ddr [0:8388607]; integer lat = 0, bl = 0, b, lat0 = 14, latr = 24, nmiss = 0, nwait = 0; reg [20:0] la = 0; reg ideal = 0;
	initial begin ideal = $test$plusargs("ideal"); void'($value$plusargs("lat0=%d", lat0)); void'($value$plusargs("latr=%d", latr)); for (b = 0; b < 8388608; b = b + 1) ddr[b] = (b >= 'h7D0000 && b < 'h7E0000) ? 16'hFFFF : 16'hDEAD; end
	always @(posedge dck) begin
		dv <= 0; dbusy <= ~ideal & ($urandom % 4) == 0;
		if (bl != 0) begin if (lat != 0) lat <= lat - 1; else begin dv <= 1; dq <= {ddr[{la[20:0],2'd3}], ddr[{la[20:0],2'd2}], ddr[{la[20:0],2'd1}], ddr[{la[20:0],2'd0}]}; la <= la + 1; bl <= bl - 1; end end
		if ((drd | dwr) & ~dbusy) begin
			if (da[28:21] != 8'h10 || da[20:18] != 3'b111) $display("RESULT: FAIL, DDR address %h", da);
			if (bl != 0) $display("RESULT: FAIL, DDR request while busy");
		end
		if (drd & ~dbusy) begin la <= da[20:0]; bl <= dbc; lat <= ideal ? 0 : lat0 + $urandom % (latr + 1) + (($urandom % 32) == 0 ? 100 : 0); nmiss <= nmiss + 1; end
		if (dwr & ~dbusy) for (b = 0; b < 4; b = b + 1) begin if (dbe[2*b]) ddr[{da[20:0], b[1:0]}][7:0] <= dd[16*b +: 8]; if (dbe[2*b+1]) ddr[{da[20:0], b[1:0]}][15:8] <= dd[16*b+8 +: 8]; end
	end
	always @(posedge clk_32) if (go & ~emu.as_n & emu.rom_nrdy & ~emu.mcu_dtack_n) nwait <= nwait + 1;

	// the MCU's look-ahead against what the stock SDRAM port sees in the same slot (one clk_32 later)
	reg pr = 0; reg [23:1] pa = 0; reg en_q = 0; integer nrd = 0, nwr = 0, nbad = 0;
	always @(posedge clk_32) begin
		en_q <= emu.mhz8_en1; pr <= emu.st_ram.pk_rd; pa <= emu.st_ram.pk_addr;
		if (go & en_q) begin
			if (pr !== (emu.sdram_req & ~emu.sdram_we) || (pr & pa !== emu.sdram_address)) begin nbad <= nbad + 1; if (nbad < 5) $display("look-ahead: %b %h, slot req %b we %b %h, bus_cycle %0d", pr, {pa,1'b0}, emu.sdram_req, emu.sdram_we, {emu.sdram_address,1'b0}, emu.bus_cycle); end
			if (pr) nrd <= nrd + 1; if (emu.sdram_req & emu.sdram_we) nwr <= nwr + 1;
		end
		else if (go & emu.sdram_req & ~(emu.bus_cycle == 2 & emu.viking_active)) begin nbad <= nbad + 1; if (nbad < 5) $display("RAM request away from the slot start"); end
	end
	initial if ($test$plusargs("prog")) forever begin #20_000 if (!emu.psram_ready) $display("%0t busy %b done %b bad %b init %b retries %0d ready %b%b cap %0.2f C%0d", $realtime, emu.st_ram.cal_busy, emu.st_ram.cal_done, emu.st_ram.cal_bad, emu.st_ram.init, emu.st_ram.retries, emu.st_ram.cal_ready1, emu.st_ram.cal_ready2, cap, emu.st_ram.cap_c); end
	pads p1 (ck1, ce1, o1, e1, i1);
	pads p2 (ck2, ce2, o2, e2, i2);
`endif
	reg [15:0] rom [0:131071]; reg tos192 = 0; integer rw = 'h5000;
	string f; integer us = 300, i;
	reg [31:0] hc = 0, hv = 0, ha = 0; integer n = 0, ncy = 0, nrom = 0; reg as_d = 1, rom_d = 1;
	function [31:0] mix(input [31:0] h, input [63:0] d); mix = ({h[26:0], h[31:27]} ^ d[31:0] ^ {d[55:32], d[63:56]}) * 32'h9E3779B1; endfunction
	// +hist: phase (clk_32 in the 500 ns cycle, 0 = first clock of bus_cycle 0) where ROM accesses start and end, and RAS falls
	integer ph = 0, k2; integer h0 [0:15], h1 [0:15], h2 [0:15]; reg [1:0] bc_d = 0; reg ras_d = 1, hist = 0;
	initial begin hist = $test$plusargs("hist"); for (k2 = 0; k2 < 16; k2 = k2 + 1) begin h0[k2] = 0; h1[k2] = 0; h2[k2] = 0; end end
	always @(posedge clk_32) begin
		bc_d <= emu.bus_cycle; ph <= (bc_d != 0 && emu.bus_cycle == 0) ? 1 : (ph + 1) % 16;
		if (go) begin ras_d <= emu.ras_n;
			if (rom_d & ~emu.rom_n) h0[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] <= h0[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] + 1;
			if (~rom_d & emu.rom_n) h1[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] <= h1[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] + 1;
			if (ras_d & ~emu.ras_n) h2[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] <= h2[(bc_d != 0 && emu.bus_cycle == 0) ? 0 : ph] + 1; end
	end
	function [15:0] pat(input integer a); pat = (a * 16'h9E37) ^ (a >> 9) ^ 16'h5A5A; endfunction
	reg go = 0;
	reg [31:0] hk = 0; integer nk = 0, lk = 0;
	always @(posedge clk_96) if (lk != 0 && go & emu.viking_active) $fwrite(lk, "%b%s", emu.viking_pix, emu.viking.h_cnt == 0 ? "\n" : "");
	always @(posedge clk_96) if (go & emu.viking_active) begin hk <= mix(hk, {60'd0, emu.viking_pix | emu.viking_hbl | emu.viking_vbl, emu.viking_hs, emu.viking_hbl, emu.viking_vbl}); if (~emu.viking_hbl & ~emu.viking_vbl) nk <= nk + 1; end
	integer lf = 0, cf = 0; reg [15:0] cd = 0;
	always @(posedge clk_32) if (go && cf != 0) begin
		if (~emu.as_n) cd <= emu.rw ? emu.cpu_din : emu.cpu_dout;
		if (~as_d & emu.as_n) $fdisplay(cf, "%h %s %h %0d", {ca, 1'b0}, crw ? "R" : "W", cd, n);
	end
	reg [23:1] ca = 0; reg crw = 0; always @(posedge clk_32) if (~emu.as_n) begin ca <= emu.mbus_a; crw <= emu.rw; end
	always @(posedge clk_32) if (go) begin
		n <= n + 1; as_d <= emu.as_n;
		hc <= mix(hc, {emu.mbus_a, emu.as_n, emu.rw, emu.uds_n, emu.lds_n, emu.dtack_n, emu.cpu_dout, 20'd0});
		hv <= mix(hv, {28'd0, emu.r, emu.g, emu.b, emu.hsync_n, emu.vsync_n, emu.de, 21'd0});
		ha <= mix(ha, {48'd0, emu.dma_snd_l, emu.dma_snd_r});
		if (as_d & ~emu.as_n) ncy <= ncy + 1; rom_d <= emu.rom_n; if (rom_d & ~emu.rom_n) nrom <= nrom + 1;
		if (lf != 0) $fdisplay(lf, "%0d %h %b%b%b%b%b %h %h | %h%h%h %b%b%b | %h", n, {emu.mbus_a, 1'b0}, emu.as_n, emu.rw, emu.uds_n, emu.lds_n, emu.dtack_n, emu.cpu_din, emu.cpu_dout, emu.r, emu.g, emu.b, emu.hsync_n, emu.vsync_n, emu.de, emu.ram_data_out);
	end
	initial begin #400_000_000 $display("RESULT: TIMEOUT"); $finish; end
	task upload(input integer from, to);                 // words, at HPS speed or faster
		begin
			@(posedge clk_32); io_index <= tos192; io_dl <= 1; repeat (4) @(posedge clk_32);
			for (i = from; i < to; i = i + 1) begin
				while (io_wait) @(posedge clk_32);
				io_addr <= 2 * i; io_dout <= {rom[i][7:0], rom[i][15:8]}; io_wr <= 1; @(posedge clk_32); io_wr <= 0;
				repeat (19) @(posedge clk_32);
			end
			repeat (40) @(posedge clk_32); io_dl <= 0;
		end
	endtask
	initial begin
		if (!$value$plusargs("rom=%s", f)) $fatal(1, "no +rom");
		if ($value$plusargs("words=%h", rw)) ; tos192 = $test$plusargs("tos192"); $readmemh(f, rom, 0, rw - 1);
		void'($value$plusargs("us=%d", us)); void'($value$plusargs("status=%h", status));
		if ($value$plusargs("clog=%s", f)) cf = $fopen(f, "w");
		if ($value$plusargs("vlog=%s", f)) lk = $fopen(f, "w");
		if ($value$plusargs("log=%s", f)) lf = $fopen(f, "w");
		status[0] = 1;
		#100 locked = 1; #2000;
		// every word of RAM gets its own value, so that each video, sound and CPU read counts
`ifndef MISTER_CHAMELEON96
		for (i = 0; i < 'h200000; i = i + 1) emu.sdram.mem[i] = pat(i);
		for (i = 'h600000; i < 'h620000; i = i + 1) emu.sdram.mem[i] = pat(i);
		for (i = 'h7D0000; i < 'h7E0000; i = i + 1) emu.sdram.mem[i] = 16'hFFFF;      // no cartridge
`endif
`ifdef MISTER_CHAMELEON96
		wait (emu.psram_ready); $display("%0t PSRAM ready", $realtime);
		for (i = 0; i < 'h200000; i = i + 1) begin p1.chip.mem[i] = pat(i) >> 8; p2.chip.mem[i] = pat(i); end
		for (i = 'h600000; i < 'h620000; i = i + 1) begin p1.chip.mem[i] = pat(i) >> 8; p2.chip.mem[i] = pat(i); end
`endif
		// both variants go on at the same time (the calibration takes ~230 us), for equal video phases
		if ($realtime > 600_000) $display("RESULT: FAIL, calibration took too long"); else #(600_000 - $realtime);
		if ($test$plusargs("fullup")) upload(0, rw);
		else begin upload(0, 32); for (i = `ifdef ZROM 0 `else 32 `endif ; i < rw; i = i + 1) `ROMMEM = rom[i]; end
		// leave reset at a fixed phase of the core's 500 ns cycle, so both builds line up
		@(posedge clk_32); wait (emu.bus_cycle != 0); wait (emu.bus_cycle == 0); @(posedge clk_32);
		status[0] = 0;
		repeat (300) @(posedge clk_32);                  // the core's own reset counter
		wait (!emu.reset); @(posedge clk_32);
		go = 1;
		#(us * 1000.0);
		$display("clk32 %0d, bus cycles %0d (ROM %0d), last PC area %h, hash cpu %h video %h audio %h", n, ncy, nrom, {emu.mbus_a, 1'b0}, hc, hv, ha);
		if (nk != 0) $display("Viking: %0d pixels, hash %h", nk, hk);
		if (hist) for (k2 = 0; k2 < 16; k2 = k2 + 1) $display("  phase %2d: ROM starts %5d ends %5d  RAS falls %5d", k2, h0[k2], h1[k2], h2[k2]);
`ifdef MISTER_CHAMELEON96
`ifdef ST_DIAG
		$display("diag %h\n %h %h %h\n %h %h %h %h", emu.cal_status, emu.dg1, emu.dg2, emu.dg3, emu.dg4, emu.dg5, emu.dg6, emu.dg7);
`endif
		$display("reads %0d writes %0d, look-ahead wrong %0d, overrun %b, DDR fetches %0d, ROM wait clk32 %0d, cal C=%0d", nrd, nwr, nbad, emu.st_ram.overrun, nmiss, nwait, emu.st_ram.cap_c);
`endif
		$finish;
	end
endmodule

// pad delays as in the template's tb_psram_pair.sv; +pad=ns moves the calibrated point C
module pads (input sclk, ce_n, input [3:0] so, oe, output reg [3:0] si = 0);
	real pad = 3.0;
	initial void'($value$plusargs("pad=%f", pad));
	reg ck_d = 0, ce_d = 1; reg [3:0] so_d = 0, oe_d = 0; tri0 [3:0] sio;
	always @(sclk) ck_d <= #(pad) sclk;
	always @(ce_n) ce_d <= #(pad + 0.3) ce_n;
	always @(so) so_d <= #(pad + 0.3) so;
	always @(oe) oe_d <= #(pad + 0.3) oe;
	assign sio = (oe_d != 0) ? so_d : 4'bzzzz;
	always @(sio) si <= #(pad) sio;
	aps6404l_model #(.TACLK_NS(3.5), .TOH_NS(0.0), .WAIT_EB(5)) chip (.sclk(ck_d), .ce_n(ce_d), .sio(sio));
endmodule
