#!/bin/bash
# The clock enable generator is VHDL: to Verilog for Verilator (USART and volume table are stubs).   prep.sh <out dir>
set -e
R=$(cd "$(dirname "$0")/../.." && pwd); O=$1; mkdir -p "$O/w"
ghdl -i --std=08 -fsynopsys -frelaxed --workdir="$O/w" $R/mfp/CEGen.vhd
ghdl -m --std=08 -fsynopsys -frelaxed --workdir="$O/w" CEGen >/dev/null; ghdl synth --std=08 -fsynopsys -frelaxed --workdir="$O/w" --out=verilog CEGen > "$O/CEGen.v"
