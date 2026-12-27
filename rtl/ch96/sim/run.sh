#!/bin/bash
# The whole core with random programs, on the PSRAM/DDR3 memory and on the stock memory.   run.sh <out dir>
# (about a minute; needs Verilator and GHDL)
#   zrom build (ROM without waits): CPU bus, video and sound hashes must equal the stock core's at 8 MHz
#   ch96 build (ROM in DDR3, random latency): same sequence of bus cycles, some later; also 16 MHz and STEroids
H=$(cd "$(dirname "$0")" && pwd); O=$(mkdir -p "$1" && cd "$1" && pwd) || exit 1
mkdir -p $O/{s,z,c,run,rom}; bash $H/prep.sh $O; for d in s z c; do cp $O/CEGen.v $O/$d/; done
cp $H/../../fx68k/*.mem $O/run/; cp $H/../../ikbd/rom/ikbd.hex $O/rom/
bash $H/build.sh stock $O/s & bash $H/build.sh zrom $O/z & bash $H/build.sh ch96 $O/c & wait
for s in 1 2 3 4; do python3 $H/gen_prog.py $s $O/p$s.hex; python3 $H/gen_prog.py $s $O/n$s.hex 2 c; python3 $H/gen_prog.py $s $O/q$s.hex - c; done; python3 $H/gen_prog.py 1 $O/v1.hex - v
cd $O/run
one() { r=$(timeout 120 ../$1 +rom=../$2.hex +status=$3 +us=$4 $5 +log=../t_$2_$3_$(basename $1)$5 | grep -v tHD); echo "$r" > ../o_$2_$3_$(basename $1)$5; }
export -f one
{ for p in p1 p2 p3 p4; do echo "s/obj_stock/vstock $p 800006 6000"; for d in 1.0 3.0 5.0; do echo "z/obj_zrom/vzrom $p 800006 6000 +pad=$d"; done; done
  for p in q1 q2 q3 q4; do echo "s/obj_stock/vstock $p 800006 5000"; echo "c/obj_ch96/vch96 $p 800006 5000 +fullup"; done
  for p in n1 n2; do echo "s/obj_stock/vstock $p 1000006 3500"; echo "c/obj_ch96/vch96 $p 1000006 3500 +pad=5.0"; done
  echo "s/obj_stock/vstock v1 10800006 3500"; echo "z/obj_zrom/vzrom v1 10800006 3500 +pad=5.0"; } | xargs -P ${JOBS:-8} -I{} bash -c 'one {}'
cd ..; h() { grep -o "hash cpu.*" $1; }; bad=0
for f in o_p?_*vzrom* o_v1_*vzrom*; do s=$(echo $f | sed 's/vzrom.*/vstock/'); if [ -n "$(h $f)" ] && [ "$(h $f)" = "$(h $s)" ] && grep -q 'look-ahead wrong 0, overrun 0' $f; then echo "PASS $f: same as the stock core at every clk_32"; else echo "FAIL $f"; bad=1; fi; done
for f in t_q?_*vch96* t_n?_*vch96*; do python3 $H/cyc.py $(echo $f | sed 's/vch96.*/vstock/') $f || bad=1; done
grep -l 'RESULT: \(FAIL\|TIMEOUT\)' o_* && bad=1
[ $bad = 0 ] && echo "RESULT: PASS" || echo "RESULT: FAIL"
