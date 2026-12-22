"""
Automated Post-Route fmax Bisection Sweep for Vivado 2020.2 (Phase 4).

Uses an efficient 2-step strategy:
  1. Initial run at a conservative period to measure actual routed critical path delay (T_est = T0 - WNS).
  2. Tight bisection (<= 5 extra runs, tol = 0.1 ns) around T_est to lock the true Post-Route
     fmax with WNS >= 0.000 ns, keeping only the winning passing reports at the canonical prefix.

Evaluates:
  - Horizontal Comparison Group (xc7z020clg400-1, OOC + SAIF):
      1. SF-UHCORDIC 16-bit 1-lane
      2. SF-UHCORDIC 24-bit 1-lane
      3. Baseline 1: Standard Unified CORDIC 16-bit
      4. Baseline 2: 64-Segment PWL LUT 16-bit
  - Dual-FPGA Multi-Lane Scalability Group (xc7z020clg400-1 & xc7k325tffg900-2, OOC):
      SF-UHCORDIC 16-bit with LANES in [1, 2, 4, 8]
"""

import os
import re
import shutil
import subprocess
import sys
import time
from typing import Optional, Tuple

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
VIVADO_BAT = "F:/Xilinx/Vivado/2020.2/bin/vivado.bat"
IMPL_TCL = f"{PROJ_ROOT}/scripts/vivado_impl.tcl"
RPT_DIR = f"{PROJ_ROOT}/results/vivado_rpt"
SAIF_PATH = f"{PROJ_ROOT}/results/sim_logs/sim_activity.saif"


def run_vivado_once(
    top: str, part: str, period_ns: float, w: int, lanes: int,
    out_prefix: str, saif_path: str, saif_strip: str
) -> Optional[float]:
    cmd = [
        VIVADO_BAT, "-mode", "batch", "-nojournal", "-nolog",
        "-source", IMPL_TCL,
        "-tclargs", top, part, f"{period_ns:.3f}", str(w), str(lanes),
        out_prefix, saif_path, saif_strip,
    ]
    t0 = time.time()
    proc = subprocess.run(cmd, capture_output=True, text=True)
    dt = time.time() - t0
    m = re.search(r"VIVADO_IMPL_DONE.*WNS=([-\d\.]+)", proc.stdout)
    if proc.returncode != 0 or not m:
        print(f"  [ERROR] Vivado failed ({dt:.1f}s) for {out_prefix} @ {period_ns:.3f}ns")
        print(proc.stdout[-800:])
        print(proc.stderr[-400:])
        return None
    wns = float(m.group(1))
    print(f"  -> {os.path.basename(out_prefix)} @ T={period_ns:.3f}ns ({1000.0/period_ns:.2f} MHz): WNS={wns:+.3f}ns ({dt:.1f}s)", flush=True)
    return wns


def bisect_fmax(
    tag: str, top: str, part: str, w: int, lanes: int,
    init_period: float, saif_path: str = "NONE", saif_strip: str = "NONE",
    tol_ns: float = 0.15, max_iters: int = 4
) -> Tuple[float, float]:
    print(f"\n=== Sweeping {tag} ({top}, {part}, W={w}, LANES={lanes}) ===", flush=True)
    final_prefix = f"{RPT_DIR}/{tag}"
    tmp_prefix = f"{RPT_DIR}/_tmp_{tag}"

    def copy_winner():
        for suf in ["_util.rpt", "_timing.rpt", "_power.rpt"]:
            if os.path.exists(tmp_prefix + suf):
                shutil.copyfile(tmp_prefix + suf, final_prefix + suf)

    # Step 1: Initial conservative run to estimate true critical path
    wns0 = run_vivado_once(top, part, init_period, w, lanes, tmp_prefix, saif_path, saif_strip)
    if wns0 is None:
        raise RuntimeError(f"Initial run failed for {tag}")

    best_T = init_period if wns0 >= 0.0 else None
    best_wns = wns0 if wns0 >= 0.0 else None
    if best_T is not None:
        copy_winner()

    # Estimate target period slightly tighter than measured delay
    t_delay = init_period - wns0
    hi = init_period if wns0 >= 0.0 else max(init_period + 2.0, t_delay + 1.0)
    lo = max(1.5, t_delay - 0.6)

    # If initial failed, first find a passing hi
    if best_T is None:
        wns_hi = run_vivado_once(top, part, hi, w, lanes, tmp_prefix, saif_path, saif_strip)
        if wns_hi is not None and wns_hi >= 0.0:
            best_T, best_wns = hi, wns_hi
            copy_winner()
        else:
            hi += 3.0
            wns_hi = run_vivado_once(top, part, hi, w, lanes, tmp_prefix, saif_path, saif_strip)
            if wns_hi is not None and wns_hi >= 0.0:
                best_T, best_wns = hi, wns_hi
                copy_winner()

    # Step 2: Bisection refinement (first try directly at t_delay + 0.05)
    probe_first = round(max(lo, min(hi - 0.05, t_delay + 0.05)), 3)
    for it in range(max_iters):
        if hi - lo <= tol_ns:
            break
        mid = probe_first if it == 0 else round(0.5 * (lo + hi), 3)
        if best_T is not None and abs(mid - best_T) < 0.03:
            break
        wns = run_vivado_once(top, part, mid, w, lanes, tmp_prefix, saif_path, saif_strip)
        if wns is None:
            lo = mid
            continue
        if wns >= 0.0:
            best_T, best_wns = mid, wns
            copy_winner()
            hi = mid
            # Tighten lo if there is still significant slack
            if wns > 0.25:
                lo = max(1.5, min(lo, mid - wns - 0.15))
        else:
            lo = mid

    # Cleanup temp files
    for suf in ["_util.rpt", "_timing.rpt", "_power.rpt"]:
        p = tmp_prefix + suf
        if os.path.exists(p):
            os.remove(p)

    print(f"  [LOCKED] {tag}: T_min={best_T:.3f}ns -> fmax={1000.0/best_T:.2f} MHz (WNS={best_wns:+.3f}ns)", flush=True)
    return best_T, best_wns


def main():
    os.makedirs(RPT_DIR, exist_ok=True)
    # Optional filter via CLI args (e.g. "group1" or "group2" or "all")
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"

    jobs_group1 = [
        # (tag, top, part, W, LANES, init_T, saif_path, saif_strip)
        ("xc7z020_sf16_L1",   "sf_uhcordic_array",   "xc7z020clg400-1", 16, 1, 6.0, SAIF_PATH, "/tb_sf_uhcordic/u_dut16"),
        ("xc7z020_sf24_L1",   "sf_uhcordic_array",   "xc7z020clg400-1", 24, 1, 7.0, SAIF_PATH, "/tb_sf_uhcordic/u_dut24"),
        ("xc7z020_base_std",  "baseline_std_cordic", "xc7z020clg400-1", 16, 1, 7.0, SAIF_PATH, "/tb_sf_uhcordic/u_base_std"),
        ("xc7z020_base_pwl",  "baseline_pwl_lut",    "xc7z020clg400-1", 16, 1, 7.0, SAIF_PATH, "/tb_sf_uhcordic/u_base_pwl"),
    ]

    jobs_group2 = [
        ("xc7z020_sf16_L2",   "sf_uhcordic_array",   "xc7z020clg400-1", 16, 2, 9.6, "NONE", "NONE"),
        ("xc7z020_sf16_L4",   "sf_uhcordic_array",   "xc7z020clg400-1", 16, 4, 9.8, "NONE", "NONE"),
        ("xc7z020_sf16_L8",   "sf_uhcordic_array",   "xc7z020clg400-1", 16, 8, 10.2, "NONE", "NONE"),
        ("xc7k325t_sf16_L1",  "sf_uhcordic_array",   "xc7k325tffg900-2", 16, 1, 7.2, SAIF_PATH, "/tb_sf_uhcordic/u_dut16"),
        ("xc7k325t_sf16_L2",  "sf_uhcordic_array",   "xc7k325tffg900-2", 16, 2, 7.4, "NONE", "NONE"),
        ("xc7k325t_sf16_L4",  "sf_uhcordic_array",   "xc7k325tffg900-2", 16, 4, 7.6, "NONE", "NONE"),
        ("xc7k325t_sf16_L8",  "sf_uhcordic_array",   "xc7k325tffg900-2", 16, 8, 8.0, "NONE", "NONE"),
    ]

    jobs = []
    if mode in ("all", "group1"):
        jobs += jobs_group1
    if mode in ("all", "group2"):
        jobs += jobs_group2

    for j in jobs:
        bisect_fmax(*j)


if __name__ == "__main__":
    main()
