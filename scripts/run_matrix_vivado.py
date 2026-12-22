"""
Execute Astra 6.3 Recommended 6-Config Unified Comparison Matrix on xc7z020clg400-1.

For each config (A..F):
  1. Fixed 100 MHz (T = 10.000 ns) Post-Route OOC + SAIF Power Run (strictly apples-to-apples power)
  2. Post-Route fmax Bisection (WNS >= 0 & WHS >= 0, max 4 iters, tol = 0.15 ns)
"""

import os
import re
import shutil
import subprocess
import time
from typing import Optional, Tuple

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
VIVADO_BAT = "F:/Xilinx/Vivado/2020.2/bin/vivado.bat"
TCL_SCRIPT = f"{PROJ_ROOT}/scripts/vivado_matrix.tcl"
RPT_DIR = f"{PROJ_ROOT}/results/vivado_rpt/matrix_v2"
SAIF_PATH = f"{PROJ_ROOT}/results/sim_logs/matrix_activity.saif"


def run_once(arch_sel: int, no_dsp_bram: int, period_ns: float, out_prefix: str, saif_strip: str) -> Optional[Tuple[float, float]]:
    cmd = [
        VIVADO_BAT, "-mode", "batch", "-nojournal", "-nolog",
        "-source", TCL_SCRIPT,
        "-tclargs", str(arch_sel), str(no_dsp_bram), f"{period_ns:.3f}",
        out_prefix, SAIF_PATH, saif_strip,
    ]
    t0 = time.time()
    proc = subprocess.run(cmd, capture_output=True, text=True)
    dt = time.time() - t0
    m = re.search(r"MATRIX_IMPL_DONE.*WNS=([-\d\.]+)\s+WHS=([-\d\.]+)", proc.stdout)
    if proc.returncode != 0 or not m:
        print(f"  [ERROR] Vivado failed ({dt:.1f}s) for {out_prefix} @ {period_ns:.3f}ns", flush=True)
        print(proc.stdout[-600:], flush=True)
        return None
    wns, whs = float(m.group(1)), float(m.group(2))
    print(f"  -> {os.path.basename(out_prefix)} @ T={period_ns:.3f}ns ({1000.0/period_ns:.2f} MHz): WNS={wns:+.3f}ns WHS={whs:+.3f}ns ({dt:.1f}s)", flush=True)
    return wns, whs


def run_config(tag: str, arch_sel: int, no_dsp_bram: int, saif_strip: str):
    print(f"\n================ {tag} (ARCH_SEL={arch_sel}, NO_DSP_BRAM={no_dsp_bram}) ================", flush=True)
    # 1. Fixed 100 MHz SAIF power & baseline timing run
    p100 = f"{RPT_DIR}/{tag}_100mhz"
    res0 = run_once(arch_sel, no_dsp_bram, 10.000, p100, saif_strip)
    if res0 is None:
        return
    wns0, whs0 = res0

    # 2. Bisect fmax starting from measured critical path delay T_est = 10.0 - wns0
    final_p = f"{RPT_DIR}/{tag}_fmax"
    tmp_p = f"{RPT_DIR}/_tmp_{tag}"

    def copy_from(src_p: str):
        for suf in ["_util.rpt", "_timing.rpt", "_power.rpt"]:
            if os.path.exists(src_p + suf):
                shutil.copyfile(src_p + suf, final_p + suf)

    best_T = 10.000 if (wns0 >= 0.0 and whs0 >= 0.0) else None
    best_wns, best_whs = (wns0, whs0) if best_T is not None else (None, None)
    if best_T is not None:
        copy_from(p100)

    t_delay = 10.000 - wns0
    hi = 10.000 if best_T is not None else max(11.0, t_delay + 1.0)
    lo = max(2.0, t_delay - 0.8)

    if best_T is None:
        res_hi = run_once(arch_sel, no_dsp_bram, hi, tmp_p, saif_strip)
        if res_hi and res_hi[0] >= 0.0 and res_hi[1] >= 0.0:
            best_T, best_wns, best_whs = hi, res_hi[0], res_hi[1]
            copy_from(tmp_p)

    probe0 = round(max(lo, min(hi - 0.1, t_delay + 0.05)), 3)
    for it in range(4):
        if hi - lo <= 0.15:
            break
        mid = probe0 if it == 0 else round(0.5 * (lo + hi), 3)
        if best_T is not None and abs(mid - best_T) < 0.05:
            break
        res = run_once(arch_sel, no_dsp_bram, mid, tmp_p, saif_strip)
        if res is None:
            lo = mid
            continue
        wns, whs = res
        if wns >= 0.0 and whs >= 0.0:
            best_T, best_wns, best_whs = mid, wns, whs
            copy_from(tmp_p)
            hi = mid
            if wns > 0.25:
                lo = max(2.0, min(lo, mid - wns - 0.15))
        else:
            lo = mid

    for suf in ["_util.rpt", "_timing.rpt", "_power.rpt"]:
        if os.path.exists(tmp_p + suf):
            os.remove(tmp_p + suf)

    print(f"  [LOCKED] {tag}: fmax={1000.0/best_T:.2f} MHz (T={best_T:.3f}ns, WNS={best_wns:+.3f}ns, WHS={best_whs:+.3f}ns)", flush=True)


def main():
    os.makedirs(RPT_DIR, exist_ok=True)
    matrix = [
        # (tag, arch_sel, no_dsp_bram, saif_strip)
        ("mat_A_prescaled_cordic", 0, 1, "/tb_matrix/u_mat_a"),
        ("mat_B_pwl64_dsp",        1, 0, "/tb_matrix/u_mat_bc"),
        ("mat_C_pwl64_nodsp",      1, 1, "/tb_matrix/u_mat_bc"),
        ("mat_D_sf_csd_8c",        2, 1, "/tb_matrix/u_mat_d"),
        ("mat_E_sf_thresh_8c",     3, 1, "/tb_matrix/u_mat_e"),
        ("mat_F_sf_pipe_9c",       4, 1, "/tb_matrix/u_mat_f"),
    ]
    for cfg in matrix:
        run_config(*cfg)


if __name__ == "__main__":
    main()
