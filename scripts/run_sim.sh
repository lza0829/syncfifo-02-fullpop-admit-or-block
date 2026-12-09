#!/bin/sh
set -e
ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/runs"
mkdir -p "$OUT"
cd "$ROOT"

RTL="rtl/fifo_mem.v rtl/fifo_ptr.v rtl/fifo_flags.v rtl/sync_fifo.v"

# 清掉上一轮的顶满同拍留痕，保证门禁只认本轮结果
rm -f "$ROOT"/harness/policies/fullpop_admit/run.log \
      "$ROOT"/harness/policies/fullpop_block/run.log

iverilog -g2012 -I rtl -o "$OUT/tb_sync_fifo.vvp" \
  $RTL tb/tb_sync_fifo.v
vvp "$OUT/tb_sync_fifo.vvp" | tee "$OUT/sim.log"
grep -q "TB_PASS" "$OUT/sim.log"

iverilog -g2012 -I rtl -o "$OUT/tb_level_marks.vvp" \
  $RTL tb/tb_level_marks.v
vvp "$OUT/tb_level_marks.vvp" | tee "$OUT/marks.log"
grep -q "MARKS_PASS" "$OUT/marks.log"

# 顶满同拍夹具：同一激励两档对跑（硬拒写 / 准入）
sh "$ROOT/scripts/run_fullpop.sh"

echo "SIM_SUITE_PASS" | tee -a "$OUT/sim.log"
