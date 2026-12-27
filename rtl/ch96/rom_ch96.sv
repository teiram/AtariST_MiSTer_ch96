`timescale 1ns/1ps

// rom_ch96 -- TOS and cartridge in DDR3, byte $10000000 + CPU address (16 MB window), behind a
// direct-mapped cache of 2^LB lines of 8 bytes. From Minimig's rom_ch96.sv; here the two clocks are
// synchronous (clk_96 = 3 x clk_32), which saves the synchronisers.
//
// The cache looks up the address at every clk_32, before AS, so a word that is there costs nothing.
// A miss fetches its line and the next one; a hit fetches the next line if it is missing.
// `nrdy` holds DTACK while the word is not there.

module rom_ch96 #(
	parameter integer LB = 12                // log2(lines): 12 = 32 KB
) (
	input  wire        clk_32,
	input  wire        sel,                  // ROM read in progress (address and AS decoded)
	input  wire [23:1] addr,
	output wire        nrdy,
	output wire [15:0] q,                    // valid while ~nrdy

	input  wire        up_wr,                // upload: one pulse per word, only while ~up_busy
	input  wire [23:1] up_addr,
	input  wire [15:0] up_data,
	output wire        up_busy,

	input  wire        clk_96,               // Avalon
	output reg  [28:0] m_address = 29'd0,
	output reg   [7:0] m_burstcount = 8'd1,
	output reg         m_read = 1'b0,
	output reg         m_write = 1'b0,
	output reg  [63:0] m_writedata = 64'd0,
	output reg   [7:0] m_byteenable = 8'd0,
	input  wire        m_waitrequest,
	input  wire [63:0] m_readdata,
	input  wire        m_readdatavalid
);
	localparam integer TB = 21 - LB;

	reg  [63:0] dmem  [0:(1<<LB)-1];
	reg  [TB:0] tmem  [0:(1<<LB)-1];         // {valid, tag}
	reg  [TB:0] tmemn [0:(1<<LB)-1];         // copy, to look up the next line at the same time
	integer i;
	initial for (i = 0; i < (1<<LB); i = i + 1) begin tmem[i] = 0; tmemn[i] = 0; end

	wire [23:3] nx = addr[23:3] + 1'd1;
	reg  [23:1] aq = 23'd0;                  // address of the lookup results
	reg  [23:3] nq = 21'd0;
	reg  [63:0] dq = 64'd0;
	reg  [TB:0] tq = 0, tnq = 0;
	reg         f_we = 1'b0, f_v = 1'b0;     // line write: fill or invalidate
	reg  [23:3] f_a = 21'd0;
	reg  [63:0] f_d = 64'd0;
	always @(posedge clk_32) begin
		if (f_we) begin
			dmem [f_a[LB+2:3]] <= f_d;
			tmem [f_a[LB+2:3]] <= {f_v, f_a[23:LB+3]};
			tmemn[f_a[LB+2:3]] <= {f_v, f_a[23:LB+3]};
		end
		aq  <= addr;
		nq  <= nx;
		dq  <= dmem [addr[LB+2:3]];
		tq  <= tmem [addr[LB+2:3]];
		tnq <= tmemn[nx[LB+2:3]];
	end

	wire same = (aq == addr);
	wire hit  = same & tq[TB]  & (tq[TB-1:0]  == aq[23:LB+3]);
	wire hitn = same & tnq[TB] & (tnq[TB-1:0] == nq[23:LB+3]);

	// the wanted word is taken from the answer directly, two clocks before the cache has it, and kept to the
	// end of the cycle
	reg         held = 1'b0;
	reg  [23:1] ha = 23'd0;
	reg  [15:0] hq = 16'd0;
	wire        hold = held & (ha == addr);
	wire [15:0] cq   = dq[{aq[2:1], 4'b0000} +: 16];
	reg         busy = 1'b0, r_wr = 1'b0, req = 1'b0;
	reg   [1:0] r_n = 2'd0, k = 2'd0;        // lines requested / stored
	reg  [23:3] r_a = 21'd0;
	reg  [15:0] r_d = 16'd0;
	reg   [7:0] r_be = 8'd0;
	reg   [1:0] got = 2'd0;                  // answers received (clk_96)
	reg  [63:0] b0 = 64'd0, b1 = 64'd0;
	wire [23:3] k_a  = r_a + k;
	wire [63:0] k_d  = k[0] ? b1 : b0;
	wire        fill = busy & (got != k);
	wire        fwd  = fill & ~r_wr & (k_a == addr[23:3]);
	always @(posedge clk_32) begin
		held <= sel & (hit | hold | fwd);
		if (~hold) begin ha <= addr; hq <= hit ? cq : k_d[{addr[2:1], 4'b0000} +: 16]; end
	end
	assign nrdy = sel & ~(hit | hold);
	assign q    = hold ? hq : cq;

	reg         settle = 1'b0;               // the lookup after a line write is not valid yet
	reg         up_p = 1'b0;
	reg  [23:1] up_a = 23'd0;
	reg  [15:0] up_d = 16'd0;
	assign up_busy = up_p | (busy & r_wr);
	always @(posedge clk_32) begin
		f_we   <= 1'b0;
		settle <= f_we;
		if (up_wr) begin up_p <= 1'b1; up_a <= up_addr; up_d <= up_data; end
		if (busy) begin
			if (fill) begin
				k <= k + 1'd1;
				if (!r_wr) begin f_we <= 1'b1; f_v <= 1'b1; f_a <= k_a; f_d <= k_d; end
				if (k + 1'd1 == r_n) busy <= 1'b0;
			end
		end
		else if (got == 2'd0) begin
			if (up_p) begin
				r_wr <= 1'b1; r_a <= up_a[23:3]; r_n <= 2'd1; r_d <= up_d; r_be <= 8'd3 << {up_a[2:1], 1'b0};
				k <= 2'd0; req <= ~req; busy <= 1'b1; up_p <= 1'b0;
				f_we <= 1'b1; f_v <= 1'b0; f_a <= up_a[23:3];
			end
			else if (sel & same & ~f_we & ~settle & ((~hit & ~hold) | (hit & ~hitn))) begin
				r_wr <= 1'b0; r_a <= hit ? nq : aq[23:3]; r_n <= hit ? 2'd1 : 2'd2;
				k <= 2'd0; req <= ~req; busy <= 1'b1;
			end
		end
	end

	// ---- clk_96: DDR3
	reg rq = 1'b0, bz = 1'b0;
	always @(posedge clk_96) begin
		rq <= req;
		if (rq != req) begin
			m_address    <= {8'b0001_0000, r_a};     // byte $10000000 / 8
			m_burstcount <= {6'd0, r_n};
			m_read       <= ~r_wr;
			m_write      <= r_wr;
			m_writedata  <= {4{r_d}};
			m_byteenable <= r_wr ? r_be : 8'hFF;
			bz           <= 1'b1;
		end
		else if ((m_read | m_write) & ~m_waitrequest) begin
			m_read  <= 1'b0;
			m_write <= 1'b0;
			if (m_write) got <= 2'd1;
		end
		if (bz & m_readdatavalid) begin
			if (got[0]) b1 <= m_readdata; else b0 <= m_readdata;
			got <= got + 1'd1;
		end
		if (bz & (got == r_n) & ~busy) begin got <= 2'd0; bz <= 1'b0; end      // clk_32 has taken everything
	end
endmodule
