"""
Exhaustive 16-Bit Full Code-Space Verification & 3-Way Rounding Ablation (v2).

Checks:
  1. Hyperbolic range reduction residual bound |r| across ALL 65,536 Q4.12 codes
     comparing legacy CSD vs. new exact threshold comparator (`k in [-12, +12]`).
  2. Exhaustive 16-bit Circular (all 25,735 codes in [-pi, pi]) and Hyperbolic
     (all 32,769 codes in [-4, 4] and all 65,536 codes in [-8, 8)) accuracy
     under 3 rounding modes: Truncation, Round-to-Nearest, and Bias-Aware Rounding.
  3. Multi-bin 1024-pt DDS benchmark reporting SFDR, quantized-input SQNR,
     and end-to-end ideal-phase SQNR.
  4. Saves clean CSVs and error arrays for dynamic table & figure generation.
"""

import math
import os
import sys
import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias, sat_signed


def eval_exhaustive_16bit(rr_mode: str, round_mode: str) -> tuple:
    base_cfg = SFUHCordicConfig(
        data_width=16, in_frac_bits=12, out_frac_bits=14,
        M=5, K=4, guard_bits=3, scheme="radix4_sd",
        rr_mode=rr_mode, round_mode=round_mode
    )
    cfg = calibrate_bias(base_cfg, n_samples=4096) if round_mode == "bias_aware" else base_cfg
    m = SFUHCordicModel(cfg)
    in_scale = float(1 << 12)
    out_scale = float(1 << 14)
    lsb = 2.0 ** (-14)

    # 1. Exhaustive Circular: all integer codes in [-floor(pi*4096), +floor(pi*4096)]
    c_lim = int(math.floor(math.pi * in_scale))  # 12867 -> 25,735 codes
    c_codes = np.arange(-c_lim, c_lim + 1, dtype=int)
    c_err = np.empty(2 * len(c_codes), dtype=np.float64)
    c_sig = np.empty(2 * len(c_codes), dtype=np.float64)
    for idx, tq in enumerate(c_codes):
        te = tq / in_scale
        xo, yo, _ = m.evaluate_int(int(tq), 0)
        rc, rs = math.cos(te), math.sin(te)
        c_sig[2 * idx] = rc
        c_sig[2 * idx + 1] = rs
        c_err[2 * idx] = (xo / out_scale) - rc
        c_err[2 * idx + 1] = (yo / out_scale) - rs

    c_sqnr = float(10.0 * np.log10(np.mean(c_sig ** 2) / (np.mean(c_err ** 2) + 1e-30)))
    c_maxae_lsb = float(np.max(np.abs(c_err)) / lsb)

    # 2. Exhaustive Hyperbolic: [-4, 4] (32,769 codes) AND full [-8, 8) (65,536 codes)
    h4_codes = np.arange(-16384, 16385, dtype=int)
    h_mant_err = np.empty(2 * len(h4_codes), dtype=np.float64)
    h_mant_sig = np.empty(2 * len(h4_codes), dtype=np.float64)
    h_exp_ref = np.empty(len(h4_codes), dtype=np.float64)
    h_exp_est = np.empty(len(h4_codes), dtype=np.float64)
    max_r_4 = 0.0
    exceed_4 = 0
    ln2_half = math.log(2.0) / 2.0

    for idx, tq in enumerate(h4_codes):
        te = tq / in_scale
        u_int, _, _, k = m.range_reduce(int(tq), 1)
        r_abs = u_int / float(1 << m.F_int)
        if r_abs > max_r_4:
            max_r_4 = r_abs
        if r_abs > ln2_half + 0.5 / in_scale:
            exceed_4 += 1

        xo, yo, k = m.evaluate_int(int(tq), 1)
        xf, yf = xo / out_scale, yo / out_scale
        re = te - k * math.log(2.0)
        h_mant_sig[2 * idx] = math.cosh(re)
        h_mant_sig[2 * idx + 1] = math.sinh(re)
        h_mant_err[2 * idx] = xf - math.cosh(re)
        h_mant_err[2 * idx + 1] = yf - math.sinh(re)
        h_exp_ref[idx] = math.exp(te)
        h_exp_est[idx] = math.ldexp(xf + yf, k)

    h_mant_sqnr = float(10.0 * np.log10(np.mean(h_mant_sig ** 2) / (np.mean(h_mant_err ** 2) + 1e-30)))
    h_mant_maxae_lsb = float(np.max(np.abs(h_mant_err)) / lsb)
    h_exp_sqnr = float(10.0 * np.log10(np.mean(h_exp_ref ** 2) / (np.mean((h_exp_est - h_exp_ref) ** 2) + 1e-30)))
    h_exp_maxrel = float(np.max(np.abs(h_exp_est - h_exp_ref) / h_exp_ref))

    # Full 65,536-code residual check
    max_r_full = 0.0
    exceed_full = 0
    for tq in range(-32768, 32768):
        u_int, _, _, _ = m.range_reduce(tq, 1)
        r_abs = u_int / float(1 << m.F_int)
        if r_abs > max_r_full:
            max_r_full = r_abs
        if r_abs > ln2_half + 0.5 / in_scale:
            exceed_full += 1

    res = {
        "rr_mode": rr_mode,
        "round_mode": round_mode,
        "circ_codes": len(c_codes),
        "circ_sqnr_db": round(c_sqnr, 3),
        "circ_maxae_lsb": round(c_maxae_lsb, 3),
        "hyp4_codes": len(h4_codes),
        "hyp_mant_sqnr_db": round(h_mant_sqnr, 3),
        "hyp_mant_maxae_lsb": round(h_mant_maxae_lsb, 3),
        "hyp_exp_sqnr_db": round(h_exp_sqnr, 3),
        "hyp_exp_maxrel_pct": round(h_exp_maxrel * 100.0, 5),
        "max_r_4": round(max_r_4, 6),
        "exceed_4": exceed_4,
        "max_r_full": round(max_r_full, 6),
        "exceed_full": exceed_full,
    }
    return res, c_err, h_mant_err


def eval_multi_bin_dds(model: SFUHCordicModel, N: int = 1024, bins=(17, 23, 53, 101)):
    in_scale = float(1 << 12)
    out_scale = float(1 << 14)
    rows = []
    for b in bins:
        sig_est = np.zeros(N, dtype=np.complex128)
        sig_ref_q = np.zeros(N, dtype=np.complex128)
        sig_ref_ideal = np.zeros(N, dtype=np.complex128)
        for n in range(N):
            phase = ((2.0 * math.pi * b * n / N + math.pi) % (2.0 * math.pi)) - math.pi
            tq = sat_signed(int(round(phase * in_scale)), 16)
            te = tq / in_scale
            xo, yo, _ = model.evaluate_int(tq, 0)
            sig_est[n] = (xo / out_scale) + 1j * (yo / out_scale)
            sig_ref_q[n] = math.cos(te) + 1j * math.sin(te)
            sig_ref_ideal[n] = math.cos(phase) + 1j * math.sin(phase)

        spec = np.fft.fft(sig_est) / N
        mag_db = 20.0 * np.log10(np.abs(spec) + 1e-15)
        fund_db = float(mag_db[b])
        mask = np.ones(N, dtype=bool)
        mask[b] = False
        sfdr = fund_db - float(np.max(mag_db[mask]))
        sqnr_q = float(10.0 * np.log10(np.mean(np.abs(sig_ref_q) ** 2) / (np.mean(np.abs(sig_est - sig_ref_q) ** 2) + 1e-30)))
        sqnr_e2e = float(10.0 * np.log10(np.mean(np.abs(sig_ref_ideal) ** 2) / (np.mean(np.abs(sig_est - sig_ref_ideal) ** 2) + 1e-30)))
        rows.append({"bin": b, "SFDR_dBc": round(sfdr, 3), "SQNR_quant_in_dB": round(sqnr_q, 3), "SQNR_e2e_ideal_dB": round(sqnr_e2e, 3)})
    return pd.DataFrame(rows)


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "results", "sim_logs")
    os.makedirs(out_dir, exist_ok=True)

    rows = []
    err_store = {}
    for rr in ["csd", "threshold"]:
        for rm in ["trunc", "nearest", "bias_aware"]:
            r, ce, he = eval_exhaustive_16bit(rr, rm)
            rows.append(r)
            if rr == "threshold":
                err_store[f"ec_{rm}"] = ce
                err_store[f"eh_{rm}"] = he

    df = pd.DataFrame(rows)
    df.to_csv(os.path.join(out_dir, "exhaustive_16bit_ablation.csv"), index=False)
    print("=== Exhaustive 16-bit Code-Space Verification & 3-Way Rounding Ablation ===")
    print(df.to_string(index=False))

    np.savez(os.path.join(out_dir, "exhaustive_ablation_errors.npz"), **err_store)

    # Multi-bin DDS benchmark on threshold + bias_aware
    cfg = calibrate_bias(SFUHCordicConfig(16, 12, 14, 5, 4, 3, "radix4_sd", "threshold", "bias_aware"), 4096)
    dds_df = eval_multi_bin_dds(SFUHCordicModel(cfg))
    dds_df.to_csv(os.path.join(out_dir, "dds_multibin.csv"), index=False)
    print("\n=== Multi-Bin 1024-pt DDS Benchmark ===")
    print(dds_df.to_string(index=False))


if __name__ == "__main__":
    main()
