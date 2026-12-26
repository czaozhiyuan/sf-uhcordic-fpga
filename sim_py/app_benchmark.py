"""
Downstream Application Benchmarks for SF-UHCORDIC (Phase 1).

1. DSP Benchmark: 1024-point DDS / FFT spectrum test (prime/odd bin FTW=23)
   - Computes SFDR (dBc) and SQNR (dB) of complex exponential exp(j*theta)
   - Saves spectrum data for IEEE ESL Fig. 2 plotting.
2. Edge AI Benchmark:
   - Softmax over 1000 random 16-class logit vectors (numerically stable exp(x - max(x)),
     underflow clamped to 0 for x < -4, FP64 reference normalization division)
     -> Max Probability Error, Mean L1 Error, KL Divergence.
   - Tanh activation over [-4, 4] via sinh(x)/cosh(x) (FP64 division)
     -> MaxAE, MAE, RMSE, SQNR (dB).
3. Bias-Ablation Error Distribution Data:
   - Saves raw error arrays (with & without bias compensation) for Fig. 2 plotting.

Outputs:
  results/sim_logs/app_benchmark.csv
  results/sim_logs/dds_spectrum.csv
  results/sim_logs/ablation_errors.npz
"""

import math
import os
import sys
import numpy as np
import pandas as pd

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias, sat_signed


def run_dds_fft_benchmark(model: SFUHCordicModel, N: int = 1024, bin_idx: int = 23):
    """Generate 1024-pt complex DDS tone at odd prime bin_idx to avoid harmonic folding."""
    in_scale = float(1 << model.cfg.in_frac_bits)
    out_scale = float(1 << model.cfg.out_frac_bits)

    sig_est = np.zeros(N, dtype=np.complex128)
    sig_ref = np.zeros(N, dtype=np.complex128)

    for n in range(N):
        # Phase wrapped into [-pi, pi)
        phase = ((2.0 * math.pi * bin_idx * n / N + math.pi) % (2.0 * math.pi)) - math.pi
        tq = sat_signed(int(round(phase * in_scale)), model.cfg.data_width)
        t_exact = tq / in_scale
        xo, yo, _ = model.evaluate_int(tq, 0)
        sig_est[n] = (xo / out_scale) + 1j * (yo / out_scale)
        sig_ref[n] = math.cos(t_exact) + 1j * math.sin(t_exact)

    # Complex FFT (rectangular window, coherent integer bin_idx)
    spec = np.fft.fft(sig_est) / N
    mag_db = 20.0 * np.log10(np.abs(spec) + 1e-15)
    fund_db = float(mag_db[bin_idx])
    mask = np.ones(N, dtype=bool)
    mask[bin_idx] = False
    max_spur_db = float(np.max(mag_db[mask]))
    sfdr_dbc = fund_db - max_spur_db

    err = sig_est - sig_ref
    sqnr_db = float(10.0 * np.log10(np.mean(np.abs(sig_ref) ** 2) / (np.mean(np.abs(err) ** 2) + 1e-30)))
    return sfdr_dbc, sqnr_db, mag_db - fund_db


def run_softmax_benchmark(model: SFUHCordicModel, num_vecs: int = 1000, dim: int = 16):
    """Numerically stable Softmax benchmark: exp(x_i - max(x)), clamp x < -4 to 0."""
    rng = np.random.default_rng(20260402)
    in_scale = float(1 << model.cfg.in_frac_bits)
    out_scale = float(1 << model.cfg.out_frac_bits)

    max_prob_errs = []
    l1_errs = []
    kl_divs = []

    for _ in range(num_vecs):
        # Typical neural network logits (Gaussian std=1.5)
        logits = rng.normal(0.0, 1.5, size=dim)
        shifted = logits - np.max(logits)

        # Reference FP64 Softmax
        exp_ref = np.exp(shifted)
        p_ref = exp_ref / np.sum(exp_ref)

        # SF-UHCORDIC exp approximation (natively supports [-8, 8) via 5-bit exp_k)
        exp_est = np.zeros(dim, dtype=np.float64)
        for i, val in enumerate(shifted):
            if val < -8.0:
                exp_est[i] = 0.0
            else:
                tq = sat_signed(int(round(float(val) * in_scale)), model.cfg.data_width)
                xo, yo, k = model.evaluate_int(tq, 1)
                exp_r = (xo + yo) / out_scale
                exp_est[i] = math.ldexp(exp_r, k)

        p_est = exp_est / (np.sum(exp_est) + 1e-30)
        max_prob_errs.append(float(np.max(np.abs(p_est - p_ref))))
        l1_errs.append(float(np.sum(np.abs(p_est - p_ref))))
        # KL(p_ref || p_est) with epsilon floor
        kl = float(np.sum(p_ref * np.log((p_ref + 1e-12) / (p_est + 1e-12))))
        kl_divs.append(max(0.0, kl))

    return (
        float(np.max(max_prob_errs)),
        float(np.mean(max_prob_errs)),
        float(np.mean(l1_errs)),
        float(np.mean(kl_divs)),
        np.array(max_prob_errs),
    )


def run_tanh_benchmark(model: SFUHCordicModel, n_pts: int = 4096):
    """Tanh(x) = sinh(x)/cosh(x) over [-4, 4] using FP64 division."""
    xs = np.linspace(-4.0, 4.0, n_pts)
    in_scale = float(1 << model.cfg.in_frac_bits)

    refs = []
    ests = []
    for x in xs:
        tq = sat_signed(int(round(float(x) * in_scale)), model.cfg.data_width)
        t_exact = tq / in_scale
        ch, sh, _ = model.evaluate_float_decoded(t_exact, 1)
        ests.append(sh / ch)
        refs.append(math.tanh(t_exact))

    refs = np.array(refs)
    ests = np.array(ests)
    err = ests - refs
    maxae = float(np.max(np.abs(err)))
    mae = float(np.mean(np.abs(err)))
    rmse = float(np.sqrt(np.mean(err ** 2)))
    sqnr = float(10.0 * np.log10(np.mean(refs ** 2) / (np.mean(err ** 2) + 1e-30)))
    return maxae, mae, rmse, sqnr


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "results", "sim_logs")
    os.makedirs(out_dir, exist_ok=True)

    # Optimal 16-bit config: radix4_sd, M=5, K=4, G=3, exact ceil threshold RR
    cfg_nobias = SFUHCordicConfig(
        data_width=16, in_frac_bits=12, out_frac_bits=14,
        M=5, K=4, guard_bits=3, scheme="radix4_sd", rr_mode="threshold", round_mode="trunc"
    )
    cfg_bias = calibrate_bias(
        SFUHCordicConfig(
            data_width=16, in_frac_bits=12, out_frac_bits=14,
            M=5, K=4, guard_bits=3, scheme="radix4_sd", rr_mode="threshold", round_mode="bias_aware"
        ),
        n_samples=4096,
    )
    print(f"Calibrated 16-bit biases: cx={cfg_bias.bias_circ_x}, cy={cfg_bias.bias_circ_y}, "
          f"hx={cfg_bias.bias_hyp_x}, hy={cfg_bias.bias_hyp_y}")

    model_bias = SFUHCordicModel(cfg_bias)
    model_nobias = SFUHCordicModel(cfg_nobias)

    # 1. DDS/FFT
    sfdr_dbc, dds_sqnr, spec_db = run_dds_fft_benchmark(model_bias, N=1024, bin_idx=23)
    pd.DataFrame({"bin": np.arange(1024), "mag_dbc": spec_db}).to_csv(
        os.path.join(out_dir, "dds_spectrum.csv"), index=False
    )

    # 2. Softmax
    sm_max_err, sm_mean_max_err, sm_l1, sm_kl, sm_err_arr = run_softmax_benchmark(model_bias)

    # 3. Tanh
    th_maxae, th_mae, th_rmse, th_sqnr = run_tanh_benchmark(model_bias)

    # 4. Collect 10,000-point ablation error distributions for Fig. 2
    rng = np.random.default_rng(20260403)
    in_scale = float(1 << cfg_bias.in_frac_bits)
    out_scale = float(1 << cfg_bias.out_frac_bits)
    th_c = rng.uniform(-math.pi, math.pi, size=10000)
    th_h = rng.uniform(-4.0, 4.0, size=10000)

    def collect_errs(m: SFUHCordicModel):
        ec, eh = [], []
        for t in th_c:
            tq = sat_signed(int(round(float(t) * in_scale)), 16)
            te = tq / in_scale
            xo, yo, _ = m.evaluate_int(tq, 0)
            ec.append((xo / out_scale) - math.cos(te))
            ec.append((yo / out_scale) - math.sin(te))
        for t in th_h:
            tq = sat_signed(int(round(float(t) * in_scale)), 16)
            te = tq / in_scale
            xo, yo, k = m.evaluate_int(tq, 1)
            re = te - k * math.log(2.0)
            eh.append((xo / out_scale) - math.cosh(re))
            eh.append((yo / out_scale) - math.sinh(re))
        return np.array(ec), np.array(eh)

    ec_nb, eh_nb = collect_errs(model_nobias)
    ec_b, eh_b = collect_errs(model_bias)

    np.savez(
        os.path.join(out_dir, "ablation_errors.npz"),
        ec_nobias=ec_nb,
        eh_nobias=eh_nb,
        ec_bias=ec_b,
        eh_bias=eh_b,
        softmax_max_errs=sm_err_arr,
    )

    summary = pd.DataFrame([
        {"benchmark": "DDS_1024pt_bin23", "metric": "SFDR_dBc", "value": round(sfdr_dbc, 3)},
        {"benchmark": "DDS_1024pt_bin23", "metric": "SQNR_dB", "value": round(dds_sqnr, 3)},
        {"benchmark": "Softmax_1000x16", "metric": "Max_Prob_Err_Worst", "value": sm_max_err},
        {"benchmark": "Softmax_1000x16", "metric": "Max_Prob_Err_Mean", "value": sm_mean_max_err},
        {"benchmark": "Softmax_1000x16", "metric": "Mean_L1_Err", "value": sm_l1},
        {"benchmark": "Softmax_1000x16", "metric": "Mean_KL_Div", "value": sm_kl},
        {"benchmark": "Tanh_4096pt", "metric": "MaxAE", "value": th_maxae},
        {"benchmark": "Tanh_4096pt", "metric": "MAE", "value": th_mae},
        {"benchmark": "Tanh_4096pt", "metric": "RMSE", "value": th_rmse},
        {"benchmark": "Tanh_4096pt", "metric": "SQNR_dB", "value": round(th_sqnr, 3)},
    ])
    csv_path = os.path.join(out_dir, "app_benchmark.csv")
    summary.to_csv(csv_path, index=False)
    print("\n=== Downstream Application Benchmarks (16-bit SF-UHCORDIC) ===")
    print(summary.to_string(index=False))


if __name__ == "__main__":
    main()
