#!/bin/bash
# build.sh stock|ch96|zrom|diag <out dir> [verilator args]     (prep.sh <out dir> first)
set -e
H=$(cd "$(dirname "$0")" && pwd); C=$H/../../..; V=$1; O=$2; shift 2
D=""; F=""
if [ $V != stock ]; then
  P=$C/template/sys/psram; D="+define+MISTER_CHAMELEON96=1 +define+ST_SIM=1"
  F="$C/rtl/ch96/st_ram.sv $C/rtl/ch96/rom_ch96.sv $P/psram.sv $P/psram_pair.sv $P/psram_cal3.sv $P/psram_dps.sv $P/sim/aps6404l_model.sv"
  [ $V = diag ] && { D="$D +define+ST_DIAG"; F="$F $C/rtl/ch96/diag_ch96.sv $P/diag/hex_overlay.sv"; }
  [ $V = zrom ] && { D="$D +define+ZROM"; F=${F/$C\/rtl\/ch96\/rom_ch96.sv/}; }
fi
echo '`define BUILD_DATE "000000"' > $O/build_id.v
cd $C
# Verilator does not take initialised unpacked wire arrays, and runs a block-local "reg cnt = 0" initialiser at every
# clock; the copy only changes those lines
sed -E "s/^wire (\[11:0\] [hv](start|end)\[8\])/logic \1/; s/^(\treg \[7:0\] cnt) = 0;/\1;/" AtariST.sv > $O/AtariST.sv
# the VERILATOR sections of the MCU compare it with the asynchronous original: not wanted here
for f in gstmcu gstshifter clockgen latch mcucontrol register shifter_video; do sed "s/ifdef VERILATOR/ifdef ORIG_ASYNC/" rtl/gstmcu/$f.v > $O/$f.v; done
verilator --binary --timing -O3 -j 12 --output-split 20000 -Wno-fatal -Wno-lint -Wno-style -Wno-MULTIDRIVEN -Wno-BLKANDNBLK $D "$@" \
  -I$O -I$C -Irtl/ikbd/hd63701 --top-module tb -Mdir $O/obj_$V -o v$V $H/tb.sv $H/stubs.sv $F $O/CEGen.v rtl/stBlitter.sv $O/AtariST.sv \
  rtl/fx68k/*.sv $O/{gstmcu,gstshifter,clockgen,latch,mcucontrol,register,shifter_video}.v \
  rtl/ikbd/*.sv rtl/ikbd/rom/MCU_BIROM.v rtl/ikbd/hd63701/HD63701*.v rtl/mfp/mfp*.v rtl/fdc1772/{fdc1772,mfm_dec,mfmt_track,scp_track}.sv rtl/fdc1772/floppy.v \
  rtl/{acsi,viking,mste_ctrl,acia,dma,ste_joypad,linedoubler,cubase2_dongle,cubase3_dongle}.v rtl/ym2149.sv > $O/build_$V.log 2>&1 || { grep -m15 -A3 '%Error' $O/build_$V.log; exit 1; }
