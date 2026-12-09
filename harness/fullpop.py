"""顶满同拍两档翻面核对：准入档与硬拒写档的拍后队尾/水位必须一起对调。"""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
POLICIES = ROOT / "harness" / "policies"
OBSERVE = re.compile(
    r"FULLPOP_OBSERVE policy=(admit|block) tail_has_new=(\d) level_after_edge=(\d+)"
)
LABELS = {"admit": "准入", "block": "硬拒写"}


def _depth() -> int:
    text = (ROOT / "rtl" / "fifo_params.vh").read_text(encoding="utf-8")
    m = re.search(r"define\s+FIFO_DEPTH\s+(\d+)", text)
    return int(m.group(1)) if m else 16


def observe(policy: str) -> dict | None:
    """Read one policy run log; None when the run has not happened yet."""
    log = POLICIES / f"fullpop_{policy}" / "run.log"
    if not log.is_file():
        return None
    text = log.read_text(encoding="utf-8", errors="replace")
    m = OBSERVE.search(text)
    return {
        "pass": "FULLPOP_PASS" in text and "FULLPOP_FAIL" not in text,
        "policy": m.group(1) if m else None,
        "tail_has_new": int(m.group(2)) if m else None,
        "level_after_edge": int(m.group(3)) if m else None,
        "lines": [ln for ln in text.splitlines() if ln.strip()][-8:],
    }


def check() -> dict:
    """两档都必须各自通过，且队尾有无与水位高低一起对调。"""
    depth = _depth()
    expect = {"admit": (1, depth), "block": (0, depth - 1)}
    obs = {p: observe(p) for p in ("admit", "block")}
    rows: list[list[str]] = []
    ok = True
    for policy in ("admit", "block"):
        o = obs[policy]
        exp_tail, exp_level = expect[policy]
        if o is None:
            rows.append([LABELS[policy], "缺运行日志", "—", "—", "错"])
            ok = False
            continue
        good = (
            o["pass"]
            and o["policy"] == policy
            and o["tail_has_new"] == exp_tail
            and o["level_after_edge"] == exp_level
        )
        ok = ok and good
        rows.append(
            [
                LABELS[policy],
                "过" if o["pass"] else "未过",
                "有" if o["tail_has_new"] else "无",
                str(o["level_after_edge"]),
                "对" if good else "错",
            ]
        )
    flip_ok = False
    if all(
        obs[p] is not None and obs[p]["tail_has_new"] is not None
        for p in ("admit", "block")
    ):
        flip_ok = (
            obs["admit"]["tail_has_new"] != obs["block"]["tail_has_new"]
            and obs["admit"]["level_after_edge"] != obs["block"]["level_after_edge"]
        )
    ok = ok and flip_ok
    return {"ok": ok, "rows": rows, "flip_ok": flip_ok, "obs": obs}
