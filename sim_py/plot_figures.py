"""
Generate Publication-Grade IEEE Double-Column Figures (300 DPI PDF + PNG)
strictly tailored for a 4-page IEEE Embedded Systems Letters (ESL) manuscript:

  1. fig2_accuracy_and_apps.pdf / .png (Double-column 7.16 x 2.55 in, 3 panels):
     (a) Circular & Hyperbolic Absolute Error Distribution (With vs. Without Bias-Aware Rounding)
     (b) 1024-pt DDS/FFT Spectrum (prime bin 23, SFDR annotated)
     (c) Edge AI Softmax Max-Probability Error Distribution (1000 x 16-class logits)

  2. fig3_dual_fpga_scalability.pdf / .png (Single-column 3.50 x 2.55 in or double-column 7.16 x 2.40 in):
     (a) Throughput (GSPS) vs. Lanes (1, 2, 4, 8) on xc7z020 vs. xc7k325t
     (b) Dynamic Power (mW) & Energy Efficiency (pJ/op) vs. Lanes

  3. aux_baseline_comparison.pdf / .png (Auxiliary normalized comparison bar chart for reference)
"""

import os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
SIM_DIR = f"{PROJ_ROOT}/results/sim_logs"
TBL_DIR = f"{PROJ_ROOT}/results/tables"
FIG_DIR = f"{PROJ_ROOT}/results/figures"

# IEEE style configuration (Times / Serif, 8-9pt, colorblind-safe Okabe-Ito palette)
plt.rcParams.update({
    "font.family": "serif",
    "font.serif": ["Times New Roman", "DejaVu Serif"],
    "font.size": 8.5,
    "axes.titlesize": 8.5,
    "axes.labelsize": 8.5,
    "xtick.labelsize": 7.5,
    "ytick.labelsize": 7.5,
    "legend.fontsize": 7.2,
    "axes.linewidth": 0.7,
    "grid.linewidth": 0.4,
    "lines.linewidth": 1.3,
    "pdf.fonttype": 42,
    "ps.fonttype": 42,
})

C_BLUE   = "#0072B2"
C_ORANGE = "#D55E00"
C_GREEN  = "#009E73"
C_PURPLE = "#CC79A7"
C_GREY   = "#666666"


def plot_fig2():
    npz = np.load(f"{SIM_DIR}/ablation_errors.npz")
    dds = pd.read_csv(f"{SIM_DIR}/dds_spectrum.csv")

    lsb = 2.0 ** (-14)
    ec_nb = np.abs(npz["ec_nobias"]) / lsb
    ec_b  = np.abs(npz["ec_bias"]) / lsb
    eh_b  = np.abs(npz["eh_bias"]) / lsb
    sm_e  = npz["softmax_max_errs"] * 1e4  # x 10^-4

    fig, axes = plt.subplots(1, 3, figsize=(7.16, 2.35), dpi=300)

    # (a) Error Distribution & Bias-Aware Rounding Ablation
    ax = axes[0]
    bins = np.linspace(0, 1.25, 30)
    ax.hist(ec_nb, bins=bins, density=True, alpha=0.45, color=C_ORANGE, label="Circ. (No Bias, 87.9 dB)")
    ax.hist(ec_b,  bins=bins, density=True, alpha=0.65, color=C_BLUE,   label="Circ. (+Bias, 91.4 dB)")
    ax.hist(eh_b,  bins=bins, density=True, histtype="step", lw=1.3, color=C_GREEN, label="Hyp. Mant. (+Bias, 87.3 dB)")
    ax.set_xlabel("Absolute Error (LSB, Q2.14)")
    ax.set_ylabel("Probability Density")
    ax.set_ylim(0, 2.85)
    ax.set_title("(a) Accuracy & Bias Ablation")
    ax.grid(True, linestyle="--", alpha=0.4)
    ax.legend(loc="upper right", frameon=True, framealpha=0.92, borderpad=0.25)

    # (b) 1024-pt DDS/FFT Spectrum
    ax = axes[1]
    bins_k = dds["bin"].values[:512]
    mag = dds["mag_dbc"].values[:512]
    ax.plot(bins_k, mag, color=C_BLUE, lw=0.7)
    ax.axhline(-88.11, color=C_ORANGE, linestyle="--", lw=0.9)
    ax.annotate("SFDR = 88.1 dBc", xy=(23, -88.11), xytext=(150, -72),
                arrowprops=dict(arrowstyle="->", color=C_ORANGE, lw=0.8),
                fontsize=7.5, color=C_ORANGE, fontweight="bold")
    ax.set_xlim(0, 512)
    ax.set_ylim(-135, 5)
    ax.set_xlabel("FFT Frequency Bin ($N=1024$)")
    ax.set_ylabel("Magnitude (dBc)")
    ax.set_title("(b) 1024-pt DDS Spectrum")
    ax.grid(True, linestyle="--", alpha=0.4)

    # (c) Softmax Max-Probability Error Distribution (zoomed to 99.5% bulk, units 1e-5)
    ax = axes[2]
    sm_e5 = npz["softmax_max_errs"] * 1e5
    ax.hist(sm_e5, bins=np.linspace(0, 5.0, 26), color=C_GREEN, alpha=0.78, edgecolor="white", linewidth=0.35)
    mean_v5 = float(np.mean(sm_e5))
    max_v5  = float(np.max(sm_e5))
    ax.axvline(mean_v5, color=C_ORANGE, linestyle="--", lw=1.1,
               label=f"Mean = {mean_v5:.2f}$\\times 10^{{-5}}$\nWorst = {max_v5/10.0:.2f}$\\times 10^{{-4}}$")
    ax.set_xlim(0, 5.0)
    ax.set_xlabel("Max Prob. Error ($\\times 10^{-5}$)")
    ax.set_ylabel("Count (1000 Vectors)")
    ax.set_title("(c) Softmax Error (16-Class)")
    ax.grid(True, linestyle="--", alpha=0.4)
    ax.legend(loc="upper right", frameon=True, framealpha=0.92, borderpad=0.25)

    fig.tight_layout(pad=0.6)
    fig.savefig(f"{FIG_DIR}/fig2_accuracy_and_apps.pdf", bbox_inches="tight")
    fig.savefig(f"{FIG_DIR}/fig2_accuracy_and_apps.png", bbox_inches="tight", dpi=300)
    plt.close(fig)
    print("Saved fig2_accuracy_and_apps.pdf/.png")


def plot_fig3():
    csv_path = f"{TBL_DIR}/vivado_summary.csv"
    if not os.path.exists(csv_path):
        print("vivado_summary.csv not found, skipping fig3.")
        return
    df = pd.read_csv(csv_path)
    z = df[df["Tag"].str.startswith("xc7z020_sf16_L")].sort_values("Lanes")
    k = df[df["Tag"].str.startswith("xc7k325t_sf16_L")].sort_values("Lanes")

    fig, axes = plt.subplots(1, 2, figsize=(7.16, 2.35), dpi=300)

    # (a) Throughput (GSPS) vs Lanes
    ax = axes[0]
    if len(z) > 0:
        ax.plot(z["Lanes"], z["Throughput_GSPS"], marker="o", color=C_BLUE, label="Zynq-7020 (xc7z020-1)")
    if len(k) > 0:
        ax.plot(k["Lanes"], k["Throughput_GSPS"], marker="s", color=C_ORANGE, label="Kintex-7 (xc7k325t-2)")
    ax.set_xticks([1, 2, 4, 8])
    ax.set_xlabel("Parallel Lanes ($L$)")
    ax.set_ylabel("Peak Throughput (GSPS)")
    ax.set_title("(a) Multi-Lane Throughput Scalability")
    ax.grid(True, linestyle="--", alpha=0.4)
    ax.legend(loc="upper left", frameon=True, framealpha=0.9)

    # (b) Dynamic Power (mW) & LUTs vs Lanes
    ax = axes[1]
    if len(z) > 0:
        ax.plot(z["Lanes"], z["Dyn_Power_mW"], marker="o", color=C_BLUE, label="Zynq-7020 Power (mW)")
    if len(k) > 0:
        ax.plot(k["Lanes"], k["Dyn_Power_mW"], marker="s", color=C_ORANGE, label="Kintex-7 Power (mW)")
    ax.set_xticks([1, 2, 4, 8])
    ax.set_xlabel("Parallel Lanes ($L$)")
    ax.set_ylabel("Dynamic Power (mW)")
    ax.set_title("(b) Dynamic Power Scaling")
    ax.grid(True, linestyle="--", alpha=0.4)
    ax.legend(loc="upper left", frameon=True, framealpha=0.9)

    fig.tight_layout(pad=0.6)
    fig.savefig(f"{FIG_DIR}/fig3_dual_fpga_scalability.pdf", bbox_inches="tight")
    fig.savefig(f"{FIG_DIR}/fig3_dual_fpga_scalability.png", bbox_inches="tight", dpi=300)
    plt.close(fig)
    print("Saved fig3_dual_fpga_scalability.pdf/.png")

    # Auxiliary normalized baseline comparison bar chart
    comp = df[df["Tag"].isin(["xc7z020_sf16_L1", "xc7z020_base_std", "xc7z020_base_pwl"])].copy()
    if len(comp) == 3:
        order = ["xc7z020_sf16_L1", "xc7z020_base_std", "xc7z020_base_pwl"]
        comp = comp.set_index("Tag").loc[order].reset_index()
        labels = ["SF-UHCORDIC\n(Proposed)", "Std Unified\nCORDIC", "PWL-64\n(DSP48)"]
        metrics = ["LUTs", "Latency_ns", "ADP_LUT_ns", "Dyn_Power_mW"]
        m_names = ["LUTs", "Latency (ns)", "ADP", "Dyn. Power"]

        ref_vals = comp.loc[0, metrics].values.astype(float)
        x = np.arange(len(metrics))
        w = 0.25

        fig, ax = plt.subplots(figsize=(3.50, 2.35), dpi=300)
        colors = [C_BLUE, C_ORANGE, C_GREEN]
        for idx_r in range(3):
            vals = comp.loc[idx_r, metrics].values.astype(float) / (ref_vals + 1e-12)
            ax.bar(x + (idx_r - 1) * w, vals, width=w, label=labels[idx_r], color=colors[idx_r], alpha=0.88)
        ax.axhline(1.0, color=C_GREY, linestyle=":", lw=0.8)
        ax.set_xticks(x)
        ax.set_xticklabels(m_names)
        ax.set_ylabel("Normalized Metric (Proposed = 1.0)")
        ax.grid(True, axis="y", linestyle="--", alpha=0.4)
        ax.legend(loc="upper center", bbox_to_anchor=(0.5, 1.24), ncol=3, frameon=False, fontsize=6.8)
        fig.tight_layout(pad=0.5)
        fig.savefig(f"{FIG_DIR}/aux_baseline_comparison.pdf", bbox_inches="tight")
        fig.savefig(f"{FIG_DIR}/aux_baseline_comparison.png", bbox_inches="tight", dpi=300)
        plt.close(fig)
        print("Saved aux_baseline_comparison.pdf/.png")


if __name__ == "__main__":
    os.makedirs(FIG_DIR, exist_ok=True)
    plot_fig2()
    plot_fig3()
