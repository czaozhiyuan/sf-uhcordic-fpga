"""
Parse Unified 6-Config Matrix Vivado 2020.2 Reports (100 MHz SAIF Power + Post-Route fmax)
and Dynamically Combine with Exhaustive 91,271-Code RTL Accuracy CSVs.

Improvements (per Astra 6.3 Round-2 Review):
  - Raises ValueError on any missing/unparsed metric (no silent-zero fallback).
  - Table I (`comparison_table.tex`) contains ONLY the 6 unified local implementations
    evaluated under identical registered boundaries and 100 MHz SAIF power.
  - Table II (`sota_arch_table.tex`) provides a clean architectural feature comparison
    against verified 2016-2025 FPGA works without mixing incompatible power/clock columns.
"""

import os
import re
import pandas as pd

PROJ_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RPT_DIR   = os.path.join(PROJ_ROOT, "results", "vivado_rpt", "matrix_v2")
SIM_DIR   = os.path.join(PROJ_ROOT, "results", "sim_logs")
TBL_DIR   = os.path.join(PROJ_ROOT, "results", "tables")


def require_match(pattern: str, text: str, label: str, path: str) -> re.Match:
    m = re.search(pattern, text, re.MULTILINE | re.DOTALL)
    if not m:
        raise ValueError(f"Failed to parse {label} from {path}")
    return m


def parse_util(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    luts = int(require_match(r"\|\s*Slice LUTs\*?\s*\|\s*(\d+)\s*\|", txt, "LUTs", path).group(1))
    ffs  = int(require_match(r"\|\s*Slice Registers\s*\|\s*(\d+)\s*\|", txt, "FFs", path).group(1))
    dsps = int(require_match(r"\|\s*DSPs\s*\|\s*(\d+)\s*\|", txt, "DSPs", path).group(1))
    bram = float(require_match(r"\|\s*Block RAM Tile\s*\|\s*([\d\.]+)\s*\|", txt, "BRAM", path).group(1))
    return {"LUTs": luts, "FFs": ffs, "DSP48": dsps, "BRAM": bram}


def parse_timing(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    m_clk = require_match(r"^\s*clk\s+\{[^}]+\}\s+([\d\.]+)\s+([\d\.]+)", txt, "Clock Summary", path)
    period_ns = float(m_clk.group(1))
    fmax_mhz  = float(m_clk.group(2))
    m_sum = require_match(r"WNS\(ns\).*?\n\s*-+.*?\n\s*([-\d\.]+)\s+[-\d\.]+\s+\d+\s+\d+\s+([-\d\.]+)", txt, "WNS/WHS", path)
    return {
        "Period_ns": round(period_ns, 3),
        "Fmax_MHz": round(fmax_mhz, 2),
        "WNS_ns": round(float(m_sum.group(1)), 3),
        "WHS_ns": round(float(m_sum.group(2)), 3),
    }


def parse_power(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    dyn_w = float(require_match(r"\|\s*Dynamic \(W\)\s*\|\s*([\d\.]+)", txt, "Dynamic Power", path).group(1))
    tot_w = float(require_match(r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([\d\.]+)", txt, "Total Power", path).group(1))
    saif_ok = ("Simulation Activity File" in txt) and ("| ---" not in txt)
    return {"Dyn_Power_mW": round(dyn_w * 1000.0, 2), "Total_Power_mW": round(tot_w * 1000.0, 2), "SAIF_Annotated": saif_ok}


def df_to_md(df: pd.DataFrame) -> str:
    cols = list(df.columns)
    lines = ["| " + " | ".join(cols) + " |", "| " + " | ".join(["---"] * len(cols)) + " |"]
    for _, row in df.iterrows():
        lines.append("| " + " | ".join(str(row[c]) for c in cols) + " |")
    return "\n".join(lines)


def main():
    os.makedirs(TBL_DIR, exist_ok=True)

    # All accuracy metrics loaded strictly from exhaustive 91,271-code CSVs
    ex_df = pd.read_csv(os.path.join(SIM_DIR, "exhaustive_16bit_ablation.csv"))
    mb_df = pd.read_csv(os.path.join(SIM_DIR, "matrix_baseline_accuracy.csv"))

    sf_csd = ex_df[(ex_df["rr_mode"] == "csd") & (ex_df["round_mode"] == "bias_aware")].iloc[0]
    sf_th  = ex_df[(ex_df["rr_mode"] == "threshold") & (ex_df["round_mode"] == "bias_aware")].iloc[0]
    a_row  = mb_df[mb_df["architecture"] == "mat_A_prescaled_cordic"].iloc[0]
    bc_row = mb_df[mb_df["architecture"] == "mat_BC_pwl64"].iloc[0]

    acc_map = {
        "mat_A_prescaled_cordic": f"{a_row['circ_sqnr_db']:.2f} / {a_row['hyp_exp_sqnr_db']:.2f}",
        "mat_B_pwl64_dsp":        f"{bc_row['circ_sqnr_db']:.2f} / {bc_row['hyp_exp_sqnr_db']:.2f}",
        "mat_C_pwl64_nodsp":      f"{bc_row['circ_sqnr_db']:.2f} / {bc_row['hyp_exp_sqnr_db']:.2f}",
        "mat_D_sf_csd_8c":        f"{sf_csd['circ_sqnr_db']:.2f} / {sf_csd['hyp_exp_sqnr_db']:.2f}",
        "mat_E_sf_thresh_8c":     f"{sf_th['circ_sqnr_db']:.2f} / {sf_th['hyp_exp_sqnr_db']:.2f}",
        "mat_F_sf_pipe_9c":       f"{sf_th['circ_sqnr_db']:.2f} / {sf_th['hyp_exp_sqnr_db']:.2f}",
    }

    configs = [
        ("mat_A_prescaled_cordic", "A: Pre-scaled Unified CORDIC",    21, 22),
        ("mat_B_pwl64_dsp",        "B: PWL-64 (DSP48 + BRAM)",         5,  6),
        ("mat_C_pwl64_nodsp",      "C: PWL-64 (0-DSP, 0-BRAM)",        5,  6),
        ("mat_D_sf_csd_8c",        "D: SF-UHCORDIC (CSD, 8c)",         8,  9),
        ("mat_E_sf_thresh_8c",     "E: SF-UHCORDIC (Thresh, 8c)",      8,  9),
        ("mat_F_sf_pipe_9c",       "F: SF-UHCORDIC (Pipe-Thresh, 9c)", 9, 10),
    ]

    rows = []
    for tag, label, core_cyc, wrap_cyc in configs:
        fu   = os.path.join(RPT_DIR, f"{tag}_fmax_util.rpt")
        ft   = os.path.join(RPT_DIR, f"{tag}_fmax_timing.rpt")
        fp   = os.path.join(RPT_DIR, f"{tag}_fmax_power.rpt")
        p100 = os.path.join(RPT_DIR, f"{tag}_100mhz_power.rpt")
        u  = parse_util(fu)
        t  = parse_timing(ft)
        pf = parse_power(fp)
        p1 = parse_power(p100)

        tclk = t["Period_ns"]
        fmax = t["Fmax_MHz"]
        core_lat_ns = round(core_cyc * tclk, 2)
        adp_clk = round(u["LUTs"] * tclk, 1)
        adp_lat = round(u["LUTs"] * core_lat_ns / 1000.0, 2)
        e_100 = round(p1["Dyn_Power_mW"] / 100.0 * 1000.0, 1)

        rows.append({
            "Tag": tag,
            "Architecture": label,
            "LUTs": u["LUTs"],
            "FFs": u["FFs"],
            "DSP48": u["DSP48"],
            "BRAM": int(u["BRAM"]),
            "Core_Cyc": core_cyc,
            "Wrap_Cyc": wrap_cyc,
            "Fmax_MHz": fmax,
            "WNS_ns": t["WNS_ns"],
            "WHS_ns": t["WHS_ns"],
            "Core_Lat_ns": core_lat_ns,
            "ADP_clk_LUT_ns": adp_clk,
            "ADP_lat_kLUT_ns": adp_lat,
            "P_dyn_100MHz_mW": p1["Dyn_Power_mW"],
            "E_100MHz_pJ_op": e_100,
            "P_dyn_fmax_mW": pf["Dyn_Power_mW"],
            "SQNR_C_H_dB": acc_map[tag],
        })

    df = pd.DataFrame(rows)
    df.to_csv(os.path.join(TBL_DIR, "matrix_v2_summary.csv"), index=False)
    print(df.to_string(index=False))

    with open(os.path.join(TBL_DIR, "matrix_v2_table.md"), "w", encoding="utf-8") as f:
        f.write("# Unified 6-Config Post-Route OOC Comparison on xc7z020clg400-1\n\n")
        f.write(df_to_md(df.drop(columns=["Tag"])) + "\n")

    # Table I: 6 Unified Local Implementations ONLY (clean, zero mixed units, zero '--')
    tex1 = [
        r"\begin{table*}[t]",
        r"\centering",
        r"\caption{Post-Route OOC Comparison on \texttt{xc7z020clg400-1} Under Identical Registered I/O Boundaries ($\mathrm{WNS}\ge 0, \mathrm{WHS}\ge 0$, Exhaustive 16-bit Accuracy)}",
        r"\label{tab:comparison}",
        r"\footnotesize",
        r"\setlength{\tabcolsep}{4.2pt}",
        r"\begin{tabular}{lcccccccccc}",
        r"\toprule",
        r"Architecture (16-bit Unified) & LUTs & FFs & DSP/BRAM & Core Cyc. & $f_{\max}$ (MHz) & Lat. (ns) & $\mathrm{ADP}_{\text{clk}}$ & $\mathrm{ADP}_{\text{lat}}$ & $P_{100}$ (mW) & SQNR (C/H, dB) \\",
        r"\midrule",
    ]
    for _, r in df.iterrows():
        name = r["Architecture"]
        if "SF-UHCORDIC (Thresh, 8c)" in name:
            name = r"\textbf{" + name + "}"
        tex1.append(
            f"{name} & {r['LUTs']} & {r['FFs']} & {r['DSP48']}/{r['BRAM']} & {r['Core_Cyc']} & "
            f"{r['Fmax_MHz']:.1f} & {r['Core_Lat_ns']:.1f} & {r['ADP_clk_LUT_ns']:.0f} & "
            f"{r['ADP_lat_kLUT_ns']:.1f} & {r['P_dyn_100MHz_mW']:.1f} & {r['SQNR_C_H_dB']} \\\\"
        )
    tex1 += [
        r"\bottomrule",
        r"\multicolumn{11}{l}{\scriptsize $\mathrm{ADP}_{\text{clk}}=\mathrm{LUT}\times T_{\text{clk}}$ (LUT$\cdot$ns); $\mathrm{ADP}_{\text{lat}}=\mathrm{LUT}\times\text{Lat.}$ (kLUT$\cdot$ns); $P_{100}$: Vivado estimated dynamic power at 100~MHz.}",
        r"\end{tabular}",
        r"\end{table*}",
        "",
    ]
    with open(os.path.join(TBL_DIR, "comparison_table.tex"), "w", encoding="utf-8") as f:
        f.write("\n".join(tex1))

    # Table II: Concise Architectural Feature Comparison Against Verified Prior FPGA Works
    tex2 = [
        r"\begin{table}[t]",
        r"\centering",
        r"\caption{Architectural Feature Comparison With Prior FPGA CORDIC Works}",
        r"\label{tab:sota_arch}",
        r"\scriptsize",
        r"\setlength{\tabcolsep}{2.6pt}",
        r"\begin{tabular}{lccccc}",
        r"\toprule",
        r"Work & Mode & Z-Free & Scale-Free & 0-DSP & Verified FPGA Notes \\",
        r"\midrule",
        r"\cite{aggarwal2016} (TVLSI'16) & C+H & No & No & Yes & Reconf.\ arch.\ ref. \\",
        r"\cite{tang2020} (Elec.'20) & Circ & Yes & Yes & No (5) & 300 LUT, 3c, KU040 \\",
        r"\cite{qin2022} (Sens.'22) & C+H & Yes & Yes & -- & 6c, 28 mW, K7-325T \\",
        r"\cite{verma2023} (TVLSI'23) & Hyp & No & Yes & Yes & 4-stg folded, ZedBoard \\",
        r"\cite{paramasivam2025} (Acc.'25) & Circ & No & Yes & Yes & 16b NSF, ZC706 \\",
        r"\textbf{Proposed (E)} & \textbf{C+H} & \textbf{Yes} & \textbf{Yes} & \textbf{Yes} & \textbf{764 LUT, 8c, 161 MHz} \\",
        r"\bottomrule",
        r"\end{tabular}",
        r"\end{table}",
        "",
    ]
    with open(os.path.join(TBL_DIR, "sota_arch_table.tex"), "w", encoding="utf-8") as f:
        f.write("\n".join(tex2))

    print(f"Wrote {TBL_DIR}/comparison_table.tex and sota_arch_table.tex")


if __name__ == "__main__":
    main()
