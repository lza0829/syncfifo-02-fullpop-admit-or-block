#!/bin/sh
# 顶满同拍夹具：同一激励按两档各跑一遍（权威翻面），日志落各自政策目录。
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
POL="$ROOT/harness/policies"
mkdir -p "$OUT" "$POL/fullpop_admit" "$POL/fullpop_block"
cd "$ROOT"

RTL="rtl/fifo_mem.v rtl/fifo_ptr.v rtl/fifo_flags.v rtl/sync_fifo.v"

# 档一：硬拒写——拍后队尾不得出现新字节，水位只随弹出下降
iverilog -g2012 -I rtl -DFULLPOP_ADMIT=0 -o "$OUT/tb_fullpop_block.vvp" \
  $RTL tb/tb_fullpop.v
vvp "$OUT/tb_fullpop_block.vvp" | tee "$POL/fullpop_block/run.log"
grep -q "FULLPOP_PASS policy=block" "$POL/fullpop_block/run.log"

# 档二：准入——拍后队尾必须核到新字节，水位守满
iverilog -g2012 -I rtl -DFULLPOP_ADMIT=1 -o "$OUT/tb_fullpop_admit.vvp" \
  $RTL tb/tb_fullpop.v
vvp "$OUT/tb_fullpop_admit.vvp" | tee "$POL/fullpop_admit/run.log"
grep -q "FULLPOP_PASS policy=admit" "$POL/fullpop_admit/run.log"

# 波形节选留痕：两档关键行并入 sim.log，供观测页与门禁回看
if [ -f "$OUT/sim.log" ]; then
  grep -h "FULLPOP_" "$POL/fullpop_block/run.log" "$POL/fullpop_admit/run.log" \
    >> "$OUT/sim.log" || true
fi
echo "FULLPOP_SUITE_PASS"
