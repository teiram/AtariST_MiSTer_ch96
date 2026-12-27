# Specify root clocks
# The Chameleon96 has no FPGA-side oscillator: all 50 MHz refclks are
# derived from the HPS h2f_user1_clk (exposed by sys_top as clk_50m).
create_clock -period "50.0 MHz"  [get_pins -compatibility_mode *|h2f_user1_clk] -name h2f_user1_clk
create_clock -period "100.0 MHz" [get_pins -compatibility_mode *|h2f_user0_clk]
create_clock -period "10.0 MHz"  [get_pins -compatibility_mode *|hdmi_i2c|out_clk] -name hdmi_sck

derive_pll_clocks
derive_clock_uncertainty

# Decouple different clock groups (to simplify routing)
set_clock_groups -exclusive \
   -group [get_clocks { *|pll|pll_inst|altera_pll_i|*[*].*|divclk}] \
   -group [get_clocks { *|pll_hdmi|pll_hdmi_inst|altera_pll_i|*|*[*].*|divclk}] \
   -group [get_clocks { *|pll_audio|pll_audio_inst|altera_pll_i|*[*].*|divclk}] \
   -group [get_clocks { hdmi_sck}] \
   -group [get_clocks { *|h2f_user0_clk}] \
   -group [get_clocks { h2f_user1_clk}]

set_false_path -to   [get_ports {LED_}]

set_false_path -to   {sys_top|cfg[*]}
set_false_path -from {sys_top|cfg[*]}
set_false_path -from {sys_top|VSET[*]}
set_false_path -to   {sys_top|wcalc[*] sys_top|hcalc[*]}
set_false_path -to   {sys_top|hdmi_width[*] sys_top|hdmi_height[*]}
set_false_path -to   {sys_top|deb_* sys_top|btn_en sys_top|btn_up}

set_multicycle_path -to {*_osd|osd_vcnt*} -setup 2
set_multicycle_path -to {*_osd|osd_vcnt*} -hold 1

set_false_path -to   {*_osd|v_cnt*}
set_false_path -to   {*_osd|v_osd_start*}
set_false_path -to   {*_osd|v_info_start*}
set_false_path -to   {*_osd|h_osd_start*}
set_false_path -from {*_osd|v_osd_start*}
set_false_path -from {*_osd|v_info_start*}
set_false_path -from {*_osd|h_osd_start*}
set_false_path -from {*_osd|rot*}
set_false_path -from {*_osd|dsp_width*}
set_false_path -to   {*_osd|half}

set_false_path -to   {sys_top|WIDTH[*] sys_top|HFP[*] sys_top|HS[*] sys_top|HBP[*] sys_top|HEIGHT[*] sys_top|VFP[*] sys_top|VS[*] sys_top|VBP[*]}
set_false_path -from {sys_top|WIDTH[*] sys_top|HFP[*] sys_top|HS[*] sys_top|HBP[*] sys_top|HEIGHT[*] sys_top|VFP[*] sys_top|VS[*] sys_top|VBP[*]}
set_false_path -to   {sys_top|FB_BASE[*] sys_top|FB_WIDTH[*] sys_top|FB_HEIGHT[*] sys_top|LFB_HMIN[*] sys_top|LFB_HMAX[*] sys_top|LFB_VMIN[*] sys_top|LFB_VMAX[*]}
set_false_path -from {sys_top|FB_BASE[*] sys_top|FB_WIDTH[*] sys_top|FB_HEIGHT[*] sys_top|LFB_HMIN[*] sys_top|LFB_HMAX[*] sys_top|LFB_VMIN[*] sys_top|LFB_VMAX[*]}
set_false_path -to   {sys_top|vol_att[*] sys_top|scaler_flt[*] sys_top|led_overtake[*] sys_top|led_state[*]}
set_false_path -from {sys_top|vol_att[*] sys_top|scaler_flt[*] sys_top|led_overtake[*] sys_top|led_state[*]}
set_false_path -from {sys_top|aflt_* sys_top|acx* sys_top|acy* sys_top|areset* sys_top|arc*}
set_false_path -from {sys_top|arx* sys_top|ary*}
set_false_path -from {sys_top|vs_line*}
set_false_path -from {sys_top|ColorBurst_Range* sys_top|PhaseInc* sys_top|pal_en sys_top|cvbs sys_top|yc_en}

set_false_path -from {sys_top|ascal|o_ihsize*}
set_false_path -from {sys_top|ascal|o_ivsize*}
set_false_path -from {sys_top|ascal|o_format*}
set_false_path -from {sys_top|ascal|o_hdown}
set_false_path -from {sys_top|ascal|o_vdown}
set_false_path -from {sys_top|ascal|o_hmin* sys_top|ascal|o_hmax* sys_top|ascal|o_vmin* sys_top|ascal|o_vmax* sys_top|ascal|o_vrrmax* sys_top|ascal|o_vrr}
set_false_path -from {sys_top|ascal|o_hdisp* sys_top|ascal|o_vdisp*}
set_false_path -from {sys_top|ascal|o_htotal* sys_top|ascal|o_vtotal*}
set_false_path -from {sys_top|ascal|o_hsstart* sys_top|ascal|o_vsstart* sys_top|ascal|o_hsend* sys_top|ascal|o_vsend*}
set_false_path -from {sys_top|ascal|o_hsize* sys_top|ascal|o_vsize*}

set_false_path -from {sys_top|mcp23009|flg_*}
set_false_path -to   {sys_top|sysmem|fpga_interfaces|clocks_resets|f2h*}

# ---------------------------------------------------------------------------
# Atari ST core (Chameleon96): one PLL (rtl/ch96/pll_ch96.v)
#   C0 clk_32 32.1 MHz, C1 clk_ram 128.3 MHz (4 x C0, PSRAM), C2 clk_cap (PSRAM capture,
#   phase-stepped), C3 clk_96 96.3 MHz (video, Viking, DDR3), C4 clk_2 2.0 MHz (keyboard)
# ---------------------------------------------------------------------------
set stpll   {sys_top|emu|pll|pll_inst|altera_pll_i|cyclonev_pll}
set clk_32  [get_clocks "$stpll|counter[0].output_counter|divclk"]
set clk_ram [get_clocks "$stpll|counter[1].output_counter|divclk"]
set clk_cap [get_clocks "$stpll|counter[2].output_counter|divclk"]
set clk_96  [get_clocks "$stpll|counter[3].output_counter|divclk"]
set clk_2   [get_clocks "$stpll|counter[4].output_counter|divclk"]

# ---- stock AtariST.sdc, in the new counter numbers
set_multicycle_path -from $clk_96 -to $clk_32 -start -setup 2
set_multicycle_path -from $clk_96 -to $clk_32 -start -hold 1
set_multicycle_path -from $clk_32 -to $clk_96 -end -setup 2
set_multicycle_path -from $clk_32 -to $clk_96 -end -hold 1
set_multicycle_path -from $clk_32 -to $clk_2 -start -setup 2
set_multicycle_path -from $clk_32 -to $clk_2 -start -hold 1

# rom_ch96 crosses between clk_32 and clk_96 at the next edge
set rom_regs [get_registers {*|emu|rom_ch96|*}]
set_multicycle_path -from $rom_regs -to $rom_regs -setup 1
set_multicycle_path -from $rom_regs -to $rom_regs -hold 0

# ---- PSRAM side
# the pad sampling on clk_cap is untimed, the calibration finds the eye
set_false_path -from $clk_ram -to $clk_cap
set_false_path -from $clk_32  -to $clk_cap
set_false_path -from $clk_96  -to $clk_cap
# keep the loan pad -> pp/pn routes equal (as in PSRAMTest and Minimig)
create_clock -name psram_sio -period 10 [get_pins -compatibility_mode {loan_io_inst|loanio_in[*]}]
set_max_delay -from [get_clocks psram_sio] -to [get_registers {*|psram:*|pp[*] *|psram:*|pn[*]}] 100
set_min_delay -from [get_clocks psram_sio] -to [get_registers {*|psram:*|pp[*] *|psram:*|pn[*]}] -100
set_max_skew  -from_clock [get_clocks psram_sio] -to [get_registers {*|psram:*|pp[*] *|psram:*|pn[*]}] 0.8

# st_ram takes the MCU's look-ahead and the writes 3 clk_ram after the clk_32 edge that sets them
# (edges 3 and 7 of its counter). Only mhz8_en1 is sampled at every clk_ram.
set ram_in [get_registers {*|st_ram:st_ram|pend *|st_ram:st_ram|p_rd *|st_ram:st_ram|p_vik *|st_ram:st_ram|m_addr[*] *|st_ram:st_ram|m_be[*] *|st_ram:st_ram|m_din[*]}]
set_multicycle_path -setup -end 3 -from $clk_32 -to $ram_in
set_multicycle_path -hold  -end 2 -from $clk_32 -to $ram_in
set_multicycle_path -setup -end 3 -from $clk_96 -to $ram_in
set_multicycle_path -hold  -end 2 -from $clk_96 -to $ram_in

# Read data loops back through the data bus to the write data. A write slot never uses it: the bus
# carries RAM data only in read cycles.
set_false_path -from [get_registers {*|st_ram:st_ram|dout[*] *|st_ram:st_ram|dout64[*]}] -to $ram_in

# A word is registered 3 clk_ram or more before the edge that closes the shifter's latch (4 at C <= 3),
# a Viking burst 5 or more before the card takes it (rtl/ch96/sim).
set_multicycle_path -setup -start 3 -from [get_registers {*|st_ram:st_ram|dout[*]}] -to $clk_32
set_multicycle_path -hold  -start 2 -from [get_registers {*|st_ram:st_ram|dout[*]}] -to $clk_32
set_multicycle_path -setup -start 3 -from [get_registers {*|st_ram:st_ram|dout64[*]}] -to $clk_96
set_multicycle_path -hold  -start 2 -from [get_registers {*|st_ram:st_ram|dout64[*]}] -to $clk_96

# quasi-static or synchronised
set_false_path -to [get_registers {*|emu|psram_ok_d}]
set_false_path -from [get_registers {*|psram_cal3:cal|*}] -to $clk_32
