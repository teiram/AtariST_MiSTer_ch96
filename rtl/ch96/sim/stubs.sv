`timescale 1ns/1ps
// Simulation stand-ins for the framework, the PLL and the VHDL leaves of the core.
// All core clocks come from tb (one VCO tick counter), so they stay phase aligned.
module pll (input refclk, output outclk_0, outclk_1, outclk_2, output locked);
	assign outclk_0 = tb.clk_96, outclk_1 = tb.clk_32, outclk_2 = tb.clk_2, locked = tb.locked;
endmodule
module pll_ch96 (input refclk, rst, output outclk_0, outclk_1, outclk_2, outclk_3, outclk_4, locked,
	input phase_en, scanclk, updn, input [4:0] cntsel, output reg phase_done);
	assign outclk_0 = tb.clk_32, outclk_1 = tb.clk_ram, outclk_2 = tb.clk_cap, outclk_3 = tb.clk_96, outclk_4 = tb.clk_2, locked = tb.locked;
	reg pe = 0;
	initial phase_done = 1;
	always @(posedge scanclk) begin
		pe <= phase_en;
		if (phase_en & ~pe) begin tb.dps(updn); phase_done <= 0; end else phase_done <= 1;
	end
endmodule
module hps_io #(parameter CONF_STR="", WIDE=0, VDNUM=1) (
	input clk_sys, inout [45:0] HPS_BUS, output [1:0] buttons, output forced_scandoubler, inout [21:0] gamma_bus, input new_vmode,
	output [20:0] joystick_0, joystick_1, joystick_2, joystick_3, output [10:0] ps2_key, output [24:0] ps2_mouse, output [7:0] ps2_mouse_ext,
	output [63:0] status, input [15:0] status_menumask, input info_req, input [7:0] info,
	output [24:0] ioctl_addr, output [15:0] ioctl_dout, output ioctl_wr, ioctl_download, output [7:0] ioctl_index, input ioctl_wait,
	input [31:0] sd_lba[VDNUM], input [5:0] sd_blk_cnt[VDNUM], input [VDNUM-1:0] sd_rd, sd_wr, output [VDNUM-1:0] sd_ack,
	output [12:0] sd_buff_addr, output [15:0] sd_buff_dout, input [15:0] sd_buff_din[VDNUM], output sd_buff_wr,
	output [VDNUM-1:0] img_mounted, output img_readonly, output [63:0] img_size, output [15:0] uart_mode, inout [35:0] EXT_BUS);
	assign buttons=0, forced_scandoubler=0, joystick_0=0, joystick_1=0, joystick_2=0, joystick_3=0, ps2_key=0, ps2_mouse=0, ps2_mouse_ext=0;
	assign status = tb.status, ioctl_addr = tb.io_addr, ioctl_dout = tb.io_dout, ioctl_wr = tb.io_wr, ioctl_download = tb.io_dl, ioctl_index = tb.io_index;
	assign tb.io_wait = ioctl_wait;
	assign sd_ack=0, sd_buff_addr=0, sd_buff_dout=0, sd_buff_wr=0, img_mounted=0, img_readonly=0, img_size=0, uart_mode=0;
endmodule
module hps_ext (input clk_sys, inout [35:0] EXT_BUS, output dio_in_strobe, output [15:0] dio_in, output dio_out_strobe, input [15:0] dio_out,
	output dma_ack, output [7:0] dma_status, output dma_nak, input [7:0] dio_status, output [3:0] dio_status_idx);
	assign dio_in_strobe=0, dio_in=0, dio_out_strobe=0, dma_ack=0, dma_status=0, dma_nak=0, dio_status_idx=0;
endmodule
module video_freak (input CLK_VIDEO, CE_PIXEL, VGA_VS, input [11:0] HDMI_WIDTH, HDMI_HEIGHT, output VGA_DE, output [12:0] VIDEO_ARX, VIDEO_ARY,
	input VGA_DE_IN, input [11:0] ARX, ARY, CROP_SIZE, input [4:0] CROP_OFF, input [2:0] SCALE);
	assign VGA_DE = VGA_DE_IN, VIDEO_ARX = 0, VIDEO_ARY = 0;
endmodule
module gamma_fast (input clk_vid, ce_pix, inout [21:0] gamma_bus, input HSync, VSync, DE, input [23:0] RGB_in, output HSync_out, VSync_out, DE_out, output [23:0] RGB_out);
	assign HSync_out=HSync, VSync_out=VSync, DE_out=DE, RGB_out=RGB_in;
endmodule
module mt32pi (input CLK_AUDIO, CLK_VIDEO, CE_PIXEL, VGA_VS, VGA_DE, input [6:0] USER_IN, output [6:0] USER_OUT, input reset, midi_tx, output midi_rx,
	output [15:0] mt32_i2s_r, mt32_i2s_l, output mt32_available, input mt32_mode_req, input [1:0] mt32_rom_req, input [7:0] mt32_sf_req,
	output [7:0] mt32_mode, mt32_rom, mt32_sf, output mt32_newmode, mt32_lcd_en, mt32_lcd_pix, mt32_lcd_update);
	assign USER_OUT=0, midi_rx=1, mt32_i2s_r=0, mt32_i2s_l=0, mt32_available=0, mt32_mode=0, mt32_rom=0, mt32_sf=0, mt32_newmode=0, mt32_lcd_en=0, mt32_lcd_pix=0, mt32_lcd_update=0;
endmodule

`ifndef MISTER_CHAMELEON96
// Same ports and data timing as rtl/sdram.v; the chip is an array.
module sdram (inout [15:0] sd_data, output [12:0] sd_addr, output [1:0] sd_dqm, sd_ba, output sd_cs, sd_we, sd_ras, sd_cas, sd_clk,
	input init, clk_96, clk_8_en, input [15:0] din, output reg [63:0] dout64, output reg [15:0] dout, input [23:0] addr, input [1:0] ds, input req, we,
	input rom_oe, input [23:0] rom_addr, output reg [15:0] rom_dout);
	reg [15:0] mem [0:(1<<23)-1];
	reg [3:0] t = 0; reg [1:0] burst_addr; reg [23:0] addr_latch = 0; reg [15:0] din_latch; reg req_latch = 0, rom_port = 0, en_d;
	wire [15:0] sd = mem[{addr_latch[22:2], burst_addr}];
	// +dram=ns / +d64=ns / +drom=ns: deliver the data that long after the sampling edge instead, to find the core's window
	real dram = 0, d64 = 0, drom = 0;
	initial begin void'($value$plusargs("dram=%f", dram)); void'($value$plusargs("d64=%f", d64)); void'($value$plusargs("drom=%f", drom)); if (dram+d64+drom != 0) $display("delays: ram %0f ram64 %0f rom %0f ns", dram, d64, drom); end
	always @(posedge clk_96) if (t == 0) begin
		if (req & ~we) begin
			if (dram != 0) dout <= #(dram) mem[addr[22:0]];
			if (d64 != 0) dout64 <= #(d64) {mem[{addr[22:2],2'd3}], mem[{addr[22:2],2'd2}], mem[{addr[22:2],2'd1}], mem[{addr[22:2],2'd0}]};
		end else if (~req & rom_oe && addr_latch != rom_addr && drom != 0) rom_dout <= #(drom) mem[rom_addr[22:0]];
	end
	integer i; initial for (i = 0; i < (1<<23); i = i + 1) mem[i] = 0;
	always @(posedge clk_96) begin
		en_d <= clk_8_en;
		if (~en_d & clk_8_en) t <= 4'hA; else t <= t + 1'd1;
		if (t == 11) t <= 0;
		if (t == 0) begin
			if (req) begin addr_latch <= addr; req_latch <= 1; din_latch <= din; rom_port <= 0; burst_addr <= addr[1:0]; end
			else if (rom_oe && addr_latch != rom_addr) begin addr_latch <= rom_addr; req_latch <= 1; rom_port <= 1; burst_addr <= rom_addr[1:0]; end
			else req_latch <= 0;
		end
		if (req_latch) begin
			if (t == 2 && we) begin if (ds[1]) mem[addr_latch[22:0]][15:8] <= din_latch[15:8]; if (ds[0]) mem[addr_latch[22:0]][7:0] <= din_latch[7:0]; end
			if ((!we || rom_port) && t >= 6 && t < 10) begin
				if (burst_addr == addr_latch[1:0]) if (rom_port) begin if (drom == 0) rom_dout <= sd; end else if (dram == 0) dout <= sd;
				if (d64 == 0) dout64[16*burst_addr +: 16] <= sd;
				burst_addr <= burst_addr + 1'd1;
			end
		end
	end
endmodule
`endif

// the volume table's contents do not matter here, only that the output follows the YM2149 state
module vol_table (input CLK, input [11:0] ADDR_A, ADDR_B, output reg [9:0] DATA_A, DATA_B);
	always @(posedge CLK) begin DATA_A <= ADDR_A[9:0] ^ ADDR_A[11:2]; DATA_B <= ADDR_B[9:0] ^ ADDR_B[11:2]; end
endmodule

// the serial port is not used by the test programs
module USART_TOP (input CLK, CEP, CEN, RESETn, DSn, CSn, RWn, input [5:1] RS, input [7:0] DATA_IN, output [7:0] DATA_OUT, output DATA_OUT_EN,
	input RC, TC, SI, output SO, SO_EN, RX_ERR_INT, RX_BUFF_INT, TX_ERR_INT, TX_BUFF_INT);
	assign DATA_OUT = 0, DATA_OUT_EN = 0, SO = 1, SO_EN = 1, RX_ERR_INT = 0, RX_BUFF_INT = 0, TX_ERR_INT = 0, TX_BUFF_INT = 0;
endmodule

`ifdef ZROM
// ROM without waits, so that only the RAM side can differ from the stock core
module rom_ch96 (input clk_32, sel, input [23:1] addr, output nrdy, output [15:0] q, input up_wr, input [23:1] up_addr, input [15:0] up_data, output up_busy,
	input clk_96, output [28:0] m_address, output [7:0] m_burstcount, output m_read, m_write, output [63:0] m_writedata, output [7:0] m_byteenable,
	input m_waitrequest, input [63:0] m_readdata, input m_readdatavalid);
	assign nrdy = 0, q = tb.ddr[addr], up_busy = 0, m_address = 0, m_burstcount = 0, m_read = 0, m_write = 0, m_writedata = 0, m_byteenable = 0;
endmodule
`endif
