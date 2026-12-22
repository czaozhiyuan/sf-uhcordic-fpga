"""
Phase 1 Pareto Parameter Sweep for SF-UHCORDIC.

Sweeps:
  - 16-bit main configuration:
      scheme in ["radix4_sd", "radix2_tail"]
      M in [4, 5, 6]
      K in [2, 3, 4, 5]
      guard_bits in [2, 3, 4]
      bias_comp in [False, True]
  - 24-bit high-precision ablation configuration:
      scheme = "radix4_sd", M in [5, 6, 7], K in [5, 6, 7, 8], guard_bits in [3, 4]

Outputs:
  results/sim_logs/param_sweep.csv
  results/sim_logs/param_sweep_24bit.csv
"""

import math
import os
import sys
import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias, sat_signed


def eval_config(cfg: SFUHCordicConfig, thetas_circ: np.ndarray, thetas_hyp: np.ndarray) -> dict:
    if cfg.bias_comp:
        cfg = calibrate_bias(cfg, n_samples=2048)
    model = SFUHCordicModel(cfg)
    in_scale = float(1 << cfg.in_frac_bits)
    out_scale = float(1 << cfg.out_frac_bits)

    # Circular evaluation (against exact math at quantized input port value)
    c_ref_x, c_ref_y = [], []
    c_est_x, c_est_y = [], []
    for th in thetas_circ:
        tq = sat_signed(int(round(float(th) * in_scale)), cfg.data_width)
        t_exact = tq / in_scale
        xo, yo, _ = model.evaluate_int(tq, 0)
        c_ref_x.append(math.cos(t_exact))
        c_ref_y.append(math.sin(t_exact))
        c_est_x.append(xo / out_scale)
        c_est_y.append(yo / out_scale)

    c_ref_x = np.array(c_ref_x)
    c_ref_y = np.array(c_ref_y)
    c_est_x = np.array(c_est_x)
    c_est_y = np.array(c_est_y)

    c_err = np.concatenate([c_est_x - c_ref_x, c_est_y - c_ref_y])
    c_sig = np.concatenate([c_ref_x, c_ref_y])
    c_maxae = float(np.max(np.abs(c_err)))
    c_mae = float(np.mean(np.abs(c_err)))
    c_rmse = float(np.sqrt(np.mean(c_err ** 2)))
    c_sqnr = float(10.0 * np.log10(np.mean(c_sig ** 2) / (np.mean(c_err ** 2) + 1e-30)))

    # Hyperbolic evaluation: both reduced-domain mantissa SQNR and reconstructed exp/cosh/sinh relative/SQNR
    h_ref_exp, h_est_exp = [], []
    h_ref_ch, h_est_ch = [], []
    h_ref_sh, h_est_sh = [], []
    h_mant_err, h_mant_sig = [], []

    for th in thetas_hyp:
        tq = sat_signed(int(round(float(th) * in_scale)), cfg.data_width)
        t_exact = tq / in_scale
        xo, yo, k = model.evaluate_int(tq, 1)
        xf = xo / out_scale
        yf = yo / out_scale

        # Exact reduced angle r = t_exact - k*ln(2)
        r_exact = t_exact - k * math.log(2.0)
        h_mant_sig.extend([math.cosh(r_exact), math.sinh(r_exact)])
        h_mant_err.extend([xf - math.cosh(r_exact), yf - math.sinh(r_exact)])

        exp_r = xf + yf
        exp_neg_r = xf - yf
        exp_est = math.ldexp(exp_r, k)
        exp_neg_est = math.ldexp(exp_neg_r, -k)
        ch_est = 0.5 * (exp_est + exp_neg_est)
        sh_est = 0.5 * (exp_est - exp_neg_est)

        h_ref_exp.append(math.exp(t_exact))
        h_est_exp.append(exp_est)
        h_ref_ch.append(math.cosh(t_exact))
        h_est_ch.append(ch_est)
        h_ref_sh.append(math.sinh(t_exact))
        h_est_sh.append(sh_est)

    h_mant_err = np.array(h_mant_err)
    h_mant_sig = np.array(h_mant_sig)
    h_mant_maxae = float(np.max(np.abs(h_mant_err)))
    h_mant_mae = float(np.mean(np.abs(h_mant_err)))
    h_mant_rmse = float(np.sqrt(np.mean(h_mant_err ** 2)))
    h_mant_sqnr = float(10.0 * np.log10(np.mean(h_mant_sig ** 2) / (np.mean(h_mant_err ** 2) + 1e-30)))

    h_ref_exp = np.array(h_ref_exp)
    h_est_exp = np.array(h_est_exp)
    h_exp_sqnr = float(10.0 * np.log10(np.mean(h_ref_exp ** 2) / (np.mean((h_est_exp - h_ref_exp) ** 2) + 1e-30)))
    h_exp_maxrel = float(np.max(np.abs(h_est_exp - h_ref_exp) / (np.abs(h_ref_exp) + 1e-30)))

    h_ref_ch = np.array(h_ref_ch)
    h_est_ch = np.array(h_est_ch)
    h_ref_sh = np.array(h_ref_sh)
    h_est_sh = np.array(h_est_sh)
    h_cs_sig = np.concatenate([h_ref_ch, h_ref_sh])
    h_cs_err = np.concatenate([h_est_ch - h_ref_ch, h_est_sh - h_ref_sh])
    h_cs_sqnr = float(10.0 * np.log10(np.mean(h_cs_sig ** 2) / (np.mean(h_cs_err ** 2) + 1e-30)))

    lsb = 2.0 ** (-cfg.out_frac_bits)
    return {
        "W": cfg.data_width,
        "scheme": cfg.scheme,
        "M": cfg.M,
        "K": cfg.K,
        "G": cfg.guard_bits,
        "bias_comp": cfg.bias_comp,
        "bias_cx": cfg.bias_circ_x,
        "bias_cy": cfg.bias_circ_y,
        "bias_hx": cfg.bias_hyp_x,
        "bias_hy": cfg.bias_hyp_y,
        "lut_entries_dual": 1 << (cfg.M + 1),
        "circ_sqnr_db": round(c_sqnr, 3),
        "circ_maxae_lsb": round(c_maxae / lsb, 3),
        "circ_mae": c_mae,
        "circ_rmse": c_rmse,
        "hyp_mant_sqnr_db": round(h_mant_sqnr, 3),
        "hyp_mant_maxae_lsb": round(h_mant_maxae / lsb, 3),
        "hyp_mant_mae": h_mant_mae,
        "hyp_mant_rmse": h_mant_rmse,
        "hyp_exp_sqnr_db": round(h_exp_sqnr, 3),
        "hyp_exp_maxrel": h_exp_maxrel,
        "hyp_cs_sqnr_db": round(h_cs_sqnr, 3),
    }


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "results", "sim_logs")
    os.makedirs(out_dir, exist_ok=True)

    rng = np.random.default_rng(20260401)
    # 2000 random + boundary points per mode for fast sweep
    bounds_c = np.array([0.0, math.pi / 4, -math.pi / 4, math.pi / 2, -math.pi / 2, math.pi, -math.pi])
    bounds_h = np.array([0.0, 0.34657359, -0.34657359, 1.0, -1.0, 2.0, -2.0, 4.0, -4.0])
    thetas_circ = np.concatenate([bounds_c, rng.uniform(-math.pi, math.pi, size=2000)])
    thetas_hyp = np.concatenate([bounds_h, rng.uniform(-4.0, 4.0, size=2000)])

    print("=== Running 16-bit Pareto Sweep ===")
    rows_16 = []
    for scheme in ["radix4_sd", "radix2_tail"]:
        for M in [4, 5, 6]:
            for K in [2, 3, 4, 5]:
                for G in [2, 3, 4]:
                    for bias_comp in [False, True]:
                        cfg = SFUHCordicConfig(
                            data_width=16,
                            in_frac_bits=12,
                            out_frac_bits=14,
                            M=M,
                            K=K,
                            guard_bits=G,
                            scheme=scheme,
                            bias_comp=bias_comp,
                        )
                        res = eval_config(cfg, thetas_circ, thetas_hyp)
                        rows_16.append(res)

    df16 = pd.DataFrame(rows_16)
    csv16 = os.path.join(out_dir, "param_sweep.csv")
    df16.to_csv(csv16, index=False)
    print(f"Saved {len(df16)} rows to {csv16}")

    # Show top Pareto candidates (M<=6, K<=4, G=3, bias_comp=True)
    sub = df16[(df16["M"] <= 6) & (df16["K"] <= 4) & (df16["G"] == 3) & (df16["bias_comp"] == True)]
    print("\n--- 16-bit Key Candidates (G=3, bias_comp=True) ---")
    cols = ["scheme", "M", "K", "lut_entries_dual", "circ_sqnr_db", "circ_maxae_lsb",
            "hyp_mant_sqnr_db", "hyp_exp_sqnr_db", "hyp_cs_sqnr_db"]
    print(sub[cols].to_string(index=False))

    # Show bias ablation for M=5, K=3 and K=4
    print("\n--- Bias Compensation Ablation (radix4_sd, M=5, G=3) ---")
    ab = df16[(df16["scheme"] == "radix4_sd") & (df16["M"] == 5) & (df16["G"] == 3) & (df16["K"].isin([3, 4]))]
    print(ab[["K", "bias_comp", "circ_sqnr_db", "circ_maxae_lsb", "hyp_mant_sqnr_db", "hyp_exp_sqnr_db"]].to_string(index=False))

    print("\n=== Running 24-bit High-Precision Ablation Sweep ===")
    rows_24 = []
    for M in [5, 6, 7]:
        for K in [5, 6, 7, 8]:
            for G in [3, 4]:
                cfg = SFUHCordicConfig(
                    data_width=24,
                    in_frac_bits=20,
                    out_frac_bits=22,
                    M=M,
                    K=K,
                    guard_bits=G,
                    scheme="radix4_sd",
                    bias_comp=True,
                )
                res = eval_config(cfg, thetas_circ, thetas_hyp)
                rows_24.append(res)

    df24 = pd.DataFrame(rows_24)
    csv24 = os.path.join(out_dir, "param_sweep_24bit.csv")
    df24.to_csv(csv24, index=False)
    print(f"Saved {len(df24)} rows to {csv24}")
    print(df24[cols].to_string(index=False))


if __name__ == "__main__":
    main()
