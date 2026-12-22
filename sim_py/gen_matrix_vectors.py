"""Generate 10,022 test vectors for both threshold (Config E/F) and legacy CSD (Config D) frontends."""
import math
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias, sat_signed


def mask_hex(val: int, width: int) -> str:
    nibbles = (width + 3) // 4
    return f"{val & ((1 << width) - 1):0{nibbles}x}"


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    sim_dir = os.path.join(root, "results", "sim_logs")
    os.makedirs(sim_dir, exist_ok=True)

    cfg_th = calibrate_bias(SFUHCordicConfig(16, 12, 14, 5, 4, 3, "radix4_sd", "threshold", "bias_aware"), 4096)
    cfg_csd = calibrate_bias(SFUHCordicConfig(16, 12, 14, 5, 4, 3, "radix4_sd", "csd", "bias_aware"), 4096)
    m_th = SFUHCordicModel(cfg_th)
    m_csd = SFUHCordicModel(cfg_csd)

    in_scale = float(1 << 12)
    rng = np.random.default_rng(20260401)
    cases = []
    for th in [0.0, math.pi / 4, -math.pi / 4, math.pi / 2, -math.pi / 2,
               3 * math.pi / 4, -3 * math.pi / 4, math.pi, -math.pi]:
        cases.append((0, sat_signed(int(round(th * in_scale)), 16)))
    for th in [0.0, 0.34657359, -0.34657359, math.log(2.0), -math.log(2.0),
               1.0, -1.0, 2.0, -2.0, 3.5, -3.5, 4.0, -4.0]:
        cases.append((1, sat_signed(int(round(th * in_scale)), 16)))
    modes = rng.integers(0, 2, size=10000)
    for m in modes:
        th = float(rng.uniform(-math.pi, math.pi)) if m == 0 else float(rng.uniform(-4.0, 4.0))
        cases.append((int(m), sat_signed(int(round(th * in_scale)), 16)))

    for fname, model in [("vectors_16b_thresh.hex", m_th), ("vectors_16b_csd.hex", m_csd)]:
        p = os.path.join(sim_dir, fname)
        with open(p, "w", encoding="utf-8") as f:
            for mode, tq in cases:
                xo, yo, ek = model.evaluate_int(tq, mode)
                f.write(f"{mode:x} {mask_hex(tq, 16)} {mask_hex(xo, 16)} {mask_hex(yo, 16)} {mask_hex(ek, 5)}\n")
        print(f"Wrote {len(cases)} vectors -> {p}")


if __name__ == "__main__":
    main()
