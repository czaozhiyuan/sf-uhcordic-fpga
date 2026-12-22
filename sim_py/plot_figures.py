"""
Generate Publication-Grade IEEE ESL 4-Page Figure (300 DPI PDF + PNG):
  fig2_ablation_and_tradeoff.pdf / .png (Double-column 7.16 x 2.35 in, 3 panels):
    (a) Exhaustive 16-bit 3-Way Rounding Ablation (Trunc vs. Nearest vs. Bias-Aware)
    (b) 1024-pt DDS Spectrum (SFDR = 88.1 dBc; end-to-end SQNR = 82.6 dB)
    (c) Same-Constraint (0-DSP / 0-BRAM) Hardware Comparison on xc7z020 (A vs. C vs. E)
"""

import os
import numpy as np
import pandas as pd
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
SIM_DIR   = f"{PROJ_ROOT}/results/sim_logs"
TBL_DIR   = f"{PROJ_ROOT}/results/tables"
FIG_DIR   = f"{PROJ_ROOT}/results/figures"

plt.rcParams.update({
    "font.family": "serif",
    "font.serif": ["Times New Roman", "DejaVu Serif"],
    "font.size": 8.2,
    "axes.titlesize": 8.4,
    "axes.labelsize": 8.2,
    "xtick.labelsize": 7.4,
    "ytick.labelsize": 7.4,
    "legend.fontsize": 6.8,
    "axes.linewidth": 0.7,
    "grid.linewidth": 0.4,
    "lines.linewidth": 1.2,
    "pdf.fonttype": 42,
    "ps.fonttype": 42,
})

C_BLUE   = "#0072B2"
C_ORANGE = "#D55E00"
C_GREEN  = "#009E73"
C_GREY   = "#555555"


def plot_fig2():
    npz = np.load(f"{SIM_DIR}/exhaustive_ablation_errors.npz")
    dds = pd.read_csv(f"{SIM_DIR}/dds_spectrum.csv")
    mat = pd.read_csv(f"{TBL_DIR}/matrix_v2_summary.csv")

    lsb = 2.0 ** (-14)
    ec_tr = np.abs(npz["ec_trunc"]) / lsb
    ec_nr = np.abs(npz["ec_nearest"]) / lsb
    ec_ba = np.abs(npz["ec_bias_aware"]) / lsb

    fig, axes = plt.subplots(1, 3, figsize=(7.16, 2.38), dpi=300)

    # (a) Exhaustive 16-bit 3-Way Rounding Ablation (25,735 circular codes)
    ax = axes[0]
    bins = np.linspace(0, 1.20, 28)
    ax.hist(ec_tr, bins=bins, density=True, histtype="step", lw=1.1, ls="--", color=C_GREY,
            label="Trunc. (87.9 dB, 1.13 LSB)")
    ax.hist(ec_nr, bins=bins, density=True, alpha=0.45, color=C_ORANGE,
            label="Nearest (90.6 dB, 1.11 LSB)")
    ax.hist(ec_ba, bins=bins, density=True, alpha=0.65, color=C_BLUE,
            label="Bias-Aware (91.4 dB, 0.95 LSB)")
    ax.axvline(1.0, color="black", ls=":", lw=0.8)
    ax.set_xlim(0, 1.20)
    ax.set_ylim(0, 3.05)
    ax.set_xlabel("Abs. Error (LSB, Exhaustive Q2.14)")
    ax.set_ylabel("Probability Density")
    ax.set_title("(a) 3-Way Rounding Ablation")
    ax.grid(True, ls="--", alpha=0.35)
    ax.legend(loc="upper right", frameon=True, framealpha=0.92, borderpad=0.22)

    # (b) 1024-pt DDS Spectrum
    ax = axes[1]
    bins_k = dds["bin"].values[:512]
    mag = dds["mag_dbc"].values[:512]
    ax.plot(bins_k, mag, color=C_BLUE, lw=0.65)
    ax.axhline(-88.11, color=C_ORANGE, ls="--", lw=0.9)
    ax.annotate("SFDR = 88.1 dBc\n(E2E SQNR = 82.6 dB)", xy=(23, -88.11), xytext=(135, -68),
                arrowprops=dict(arrowstyle="->", color=C_ORANGE, lw=0.8),
                fontsize=7.0, color=C_ORANGE, fontweight="bold")
    ax.set_xlim(0, 512)
    ax.set_ylim(-135, 5)
    ax.set_xlabel("FFT Frequency Bin ($N=1024$)")
    ax.set_ylabel("Magnitude (dBc)")
    ax.set_title("(b) 1024-pt DDS Spectrum")
    ax.grid(True, ls="--", alpha=0.35)

    # (c) 0-DSP / 0-BRAM Hardware Tradeoff on xc7z020 (Normalized to Config E = 1.0)
    ax = axes[2]
    order = ["mat_E_sf_thresh_8c", "mat_A_prescaled_cordic", "mat_C_pwl64_nodsp"]
    sub = mat.set_index("Tag").loc[order].reset_index()
    metrics = ["LUTs", "Core_Lat_ns", "ADP_clk_LUT_ns", "P_dyn_100MHz_mW"]
    m_labels = ["LUTs", "Lat.\n(ns)", r"$\mathrm{ADP}_{\mathrm{clk}}$", r"$P_{100}$" + "\n(mW)"]
    names = ["SF-UHCORDIC (E)", "Pre-scaled CORDIC (A)", "0-DSP/BRAM PWL (C)"]
    colors = [C_BLUE, C_ORANGE, C_GREEN]

    ref = sub.loc[0, metrics].values.astype(float)
    x = np.arange(len(metrics))
    w = 0.26
    for i in range(3):
        vals = sub.loc[i, metrics].values.astype(float) / ref
        ax.bar(x + (i - 1) * w, vals, width=w, label=names[i], color=colors[i], alpha=0.88)
    ax.axhline(1.0, color=C_GREY, ls=":", lw=0.8)
    ax.set_xticks(x)
    ax.set_xticklabels(m_labels)
    ax.set_ylim(0, 3.65)
    ax.set_ylabel("Normalized (Proposed = 1.0)")
    ax.set_title("(c) 0-DSP/0-BRAM Comparison")
    ax.grid(True, axis="y", ls="--", alpha=0.35)
    ax.legend(loc="upper center", frameon=True, framealpha=0.92, borderpad=0.2, fontsize=6.2, ncol=1)

    fig.tight_layout(pad=0.55)
    fig.savefig(f"{FIG_DIR}/fig2_ablation_and_tradeoff.pdf", bbox_inches="tight")
    fig.savefig(f"{FIG_DIR}/fig2_ablation_and_tradeoff.png", bbox_inches="tight", dpi=300)
    plt.close(fig)
    print("Saved fig2_ablation_and_tradeoff.pdf/.png")


if __name__ == "__main__":
    os.makedirs(FIG_DIR, exist_ok=True)
    plot_fig2()
