# Atari ST on the Chameleon96

Board status (Dec 27 2026): TOS 2.06 starts GEM; mouse, sound and a floppy game (OutRun) work. Not tested yet: cold power-on
series, long runs, STE and Mega STE, more than 1 MB, hard disk, floppy writes, Viking.

Main_MiSTer_ch96 must have upstream's `10e58bf` "AtariST: fix startup". Without it Main does not recognise the core: no
AtariST menu, no TOS upload, black screen.

| | DE10-Nano | Chameleon96 |
|---|---|---|
| RAM up to 14 MB, video, sound, Viking | SDRAM | the two PSRAMs in lockstep, 16 MB (`st_ram.sv`, `template/sys/psram/psram_pair.sv`) |
| TOS, cartridge | SDRAM | DDR3 at $10000000 + CPU address, with a 32 KB cache (`rom_ch96.sv`) |

Everything is behind `MISTER_CHAMELEON96`; the ports added to `gstmcu.v` and the `SYNC` parameter of `viking.v` do not
change the stock build. Project: `AtariST_ch96.qpf/.qsf/.sdc`, `files_ch96.qip`.

## RAM

The MCU has two fixed RAM slots per 500 ns (CPU, video/sound). `gstmcu.v` announces each RAS one clk_32 earlier
(`PK_RAS`, `PK_RD`). A read starts 3 clk_ram (128.3 MHz = 4 x clk_32) into that clock, a write 3 clk_ram after RAS. Data
can come up to 175 ns after the stock sampling point (187 ns after RAS) at 8 MHz, measured by delaying the stock
memory model; it is there 3 clk_ram or more before.

- Mega STE at 16 MHz: the CPU takes RAM data earlier, so RAM reads hold DTACK for 4 clk_32 (`ram_nrdy`): 2 % slower.
- The 125 ns RAM cycle (`turbo_bus`: Mega STE cache bit, STEroids) is not possible with the PSRAMs and stays off. STEroids
  runs at 16 MHz on the normal bus, about 1.5 times slower than on the DE10 in the test programs.
- Viking: 4-word bursts in the video slot; the card takes them 12 pixel clocks later than stock.

## ROM

It does not fit in the block RAM left over, and its accesses overlap the video slot of the PSRAMs. A word in the cache costs no wait
state; a miss holds DTACK (`rom_nrdy`) and fetches two lines. Test programs lose 0.2 to 0.4 % with a cold cache.
Code in RAM is not affected.

## Simulation

`bash rtl/ch96/sim/run.sh <out dir>` (one minute; Verilator, GHDL): the whole core, with random programs (CPU, blitter,
video, DMA sound) on the chip models. At 8 MHz and with a ROM without waits, CPU bus, video and sound are the stock core's at every
clk_32. With the ROM in DDR3 and at 16 MHz, the sequence of bus cycles is the same.
Not covered: floppy, ACSI and their DMA, real software.

Real TOS images can be booted too: `+rom=<hex> +words=20000` (hex, 256 KB) or `+words=18000 +tos192`, `+status=2`, and `+clog=<file>`
for one line per bus cycle.

## Diagnostics

Project `AtariST_ch96_diag.qpf` (its own, so that Quartus does not rewrite `AtariST_ch96.qpf`) draws eight rows of hex on the picture: calibration, reset vectors as read, upload count and sum, a
check of RAM reads against the last writes, the first exception (`diag_ch96.sv` lists the fields). It misses timing on the
overlay's own paths; do not publish it.
