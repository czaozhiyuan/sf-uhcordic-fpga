"""Generate exhaustive 91,271-code vector file (all 25,735 circular + all 65,536 hyperbolic Q4.12 codes)."""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias


def mask_hex(val: int, width: int) -> str:
    nibbles = (width + 3) // 4
    return f"{val & ((1 << width) - 1):0{nibbles}x}"


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_path = os.path.join(root, "results", "sim_logs", "vectors_exhaustive_91271.hex")
    cfg = calibrate_bias(
        SFUHCordicConfig(16, 12, 14, 5, 4, 3, "radix4_sd", "threshold", "bias_aware"),
        4096,
    )
    m = SFUHCordicModel(cfg)

    count = 0
    with open(out_path, "w", encoding="utf-8") as f:
        # All 25,735 circular codes in [-pi, pi]
        for tq in range(-12867, 12868):
            xo, yo, ek = m.evaluate_int(tq, 0)
            f.write(f"0 {mask_hex(tq, 16)} {mask_hex(xo, 16)} {mask_hex(yo, 16)} {mask_hex(ek, 5)}\n")
            count += 1
        # All 65,536 hyperbolic codes in [-8, +8)
        for tq in range(-32768, 32768):
            xo, yo, ek = m.evaluate_int(tq, 1)
            f.write(f"1 {mask_hex(tq, 16)} {mask_hex(xo, 16)} {mask_hex(yo, 16)} {mask_hex(ek, 5)}\n")
            count += 1
    print(f"Wrote {count} exhaustive vectors -> {out_path}")


if __name__ == "__main__":
    main()
