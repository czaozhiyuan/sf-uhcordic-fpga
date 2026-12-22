"""Evaluate exact RTL accuracy of Baseline 1 (STD CORDIC) and Baseline 2 (PWL LUT) from xsim CSV logs."""
import math
import os
import numpy as np
import pandas as pd


def eval_csv(csv_path: str, name: str) -> dict:
    df = pd.read_csv(csv_path)
    in_scale = float(1 << 12)
    out_scale = float(1 << 14)
    lsb = 2.0 ** (-14)

    # Circular
    dfc = df[df["mode"] == 0]
    th_c = dfc["theta_q"].values / in_scale
    ref_cx = np.cos(th_c)
    ref_cy = np.sin(th_c)
    est_cx = dfc["x_out"].values / out_scale
    est_cy = dfc["y_out"].values / out_scale
    c_err = np.concatenate([est_cx - ref_cx, est_cy - ref_cy])
    c_sig = np.concatenate([ref_cx, ref_cy])
    c_sqnr = float(10.0 * np.log10(np.mean(c_sig ** 2) / (np.mean(c_err ** 2) + 1e-30)))
    c_maxae_lsb = float(np.max(np.abs(c_err)) / lsb)
    c_mae = float(np.mean(np.abs(c_err)))

    # Hyperbolic
    dfh = df[df["mode"] == 1]
    th_h = dfh["theta_q"].values / in_scale
    k_h = dfh["exp_k"].values
    r_h = th_h - k_h * math.log(2.0)
    ref_hx = np.cosh(r_h)
    ref_hy = np.sinh(r_h)
    est_hx = dfh["x_out"].values / out_scale
    est_hy = dfh["y_out"].values / out_scale
    h_err = np.concatenate([est_hx - ref_hx, est_hy - ref_hy])
    h_sig = np.concatenate([ref_hx, ref_hy])
    h_sqnr = float(10.0 * np.log10(np.mean(h_sig ** 2) / (np.mean(h_err ** 2) + 1e-30)))
    h_maxae_lsb = float(np.max(np.abs(h_err)) / lsb)

    # Reconstructed exp(x)
    exp_ref = np.exp(th_h)
    exp_est = np.ldexp(est_hx + est_hy, k_h.astype(int))
    h_exp_sqnr = float(10.0 * np.log10(np.mean(exp_ref ** 2) / (np.mean((exp_est - exp_ref) ** 2) + 1e-30)))

    return {
        "architecture": name,
        "circ_sqnr_db": round(c_sqnr, 3),
        "circ_maxae_lsb": round(c_maxae_lsb, 3),
        "circ_mae": c_mae,
        "hyp_mant_sqnr_db": round(h_sqnr, 3),
        "hyp_mant_maxae_lsb": round(h_maxae_lsb, 3),
        "hyp_exp_sqnr_db": round(h_exp_sqnr, 3),
    }


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    sim_dir = os.path.join(root, "results", "sim_logs")
    rows = [
        eval_csv(os.path.join(sim_dir, "rtl_baseline_std_out.csv"), "Baseline1_STD_CORDIC_16b"),
        eval_csv(os.path.join(sim_dir, "rtl_baseline_pwl_out.csv"), "Baseline2_PWL64_LUT_16b"),
    ]
    df = pd.DataFrame(rows)
    out_csv = os.path.join(sim_dir, "rtl_baseline_accuracy.csv")
    df.to_csv(out_csv, index=False)
    print("=== RTL Baseline Accuracy (10,022 Vectors) ===")
    print(df.to_string(index=False))


if __name__ == "__main__":
    main()
