"""
Parse Unified 6-Config Matrix Vivado 2020.2 Reports (100 MHz SAIF Power + Post-Route fmax)
and Dynamically Combine with Exhaustive/RTL Accuracy CSVs & Verified SOTA CSV.
Zero hardcoded accuracy strings, zero 'nan' cells in LaTeX output.
"""

import os
import re
import pandas as pd

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
RPT_DIR   = f"{PROJ_ROOT}/results/vivado_rpt/matrix_v2"
SIM_DIR   = f"{PROJ_ROOT}/results/sim_logs"
TBL_DIR   = f"{PROJ_ROOT}/results/tables"
PAPER_DIR = f"{PROJ_ROOT}/paper"


def parse_util(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    def grab(pat):
        m = re.search(pat, txt)
        return int(m.group(1)) if m else 0
    luts = grab(r"\|\s*Slice LUTs\*?\s*\|\s*(\d+)\s*\|")
    ffs  = grab(r"\|\s*Slice Registers\s*\|\s*(\d+)\s*\|")
    dsps = grab(r"\|\s*DSPs\s*\|\s*(\d+)\s*\|")
    m_b  = re.search(r"\|\s*Block RAM Tile\s*\|\s*([\d\.]+)\s*\|", txt)
    bram = float(m_b.group(1)) if m_b else 0.0
    return {"LUTs": luts, "FFs": ffs, "DSP48": dsps, "BRAM": bram}


def parse_timing(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    m_clk = re.search(r"^\s*clk\s+\{[^}]+\}\s+([\d\.]+)\s+([\d\.]+)", txt, re.MULTILINE)
    period_ns = float(m_clk.group(1)) if m_clk else 0.0
    fmax_mhz  = float(m_clk.group(2)) if m_clk else (1000.0 / period_ns if period_ns > 0 else 0.0)
    m_sum = re.search(r"WNS\(ns\).*?\n\s*-+.*?\n\s*([-\d\.]+)\s+[-\d\.]+\s+\d+\s+\d+\s+([-\d\.]+)", txt, re.DOTALL)
    wns = float(m_sum.group(1)) if m_sum else 0.0
    whs = float(m_sum.group(2)) if m_sum else 0.0
    return {"Period_ns": round(period_ns, 3), "Fmax_MHz": round(fmax_mhz, 2), "WNS_ns": round(wns, 3), "WHS_ns": round(whs, 3)}


def parse_power(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    def grab_w(pat):
        m = re.search(pat, txt)
        return float(m.group(1)) if m else 0.0
    dyn_w = grab_w(r"\|\s*Dynamic \(W\)\s*\|\s*([\d\.]+)")
    tot_w = grab_w(r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([\d\.]+)")
    return {"Dyn_Power_mW": round(dyn_w * 1000.0, 2), "Total_Power_mW": round(tot_w * 1000.0, 2)}


def df_to_md(df: pd.DataFrame) -> str:
    cols = list(df.columns)
    lines = ["| " + " | ".join(cols) + " |", "| " + " | ".join(["---"] * len(cols)) + " |"]
    for _, row in df.iterrows():
        lines.append("| " + " | ".join(str(row[c]) for c in cols) + " |")
    return "\n".join(lines)


def main():
    os.makedirs(TBL_DIR, exist_ok=True)

    # Dynamically load accuracy from CSVs (zero hardcoding!)
    ex_df = pd.read_csv(f"{SIM_DIR}/exhaustive_16bit_ablation.csv")
    mb_df = pd.read_csv(f"{SIM_DIR}/matrix_baseline_accuracy.csv")

    sf_csd_row = ex_df[(ex_df["rr_mode"] == "csd") & (ex_df["round_mode"] == "bias_aware")].iloc[0]
    sf_th_row  = ex_df[(ex_df["rr_mode"] == "threshold") & (ex_df["round_mode"] == "bias_aware")].iloc[0]
    a_row = mb_df[mb_df["architecture"] == "mat_A_prescaled_cordic"].iloc[0]
    bc_row = mb_df[mb_df["architecture"] == "mat_BC_pwl64"].iloc[0]

    acc_map = {
        "mat_A_prescaled_cordic": f"{a_row['circ_sqnr_db']:.1f} / {a_row['hyp_exp_sqnr_db']:.1f}",
        "mat_B_pwl64_dsp":        f"{bc_row['circ_sqnr_db']:.1f} / {bc_row['hyp_exp_sqnr_db']:.1f}",
        "mat_C_pwl64_nodsp":      f"{bc_row['circ_sqnr_db']:.1f} / {bc_row['hyp_exp_sqnr_db']:.1f}",
        "mat_D_sf_csd_8c":        f"{sf_csd_row['circ_sqnr_db']:.1f} / {sf_csd_row['hyp_exp_sqnr_db']:.1f}",
        "mat_E_sf_thresh_8c":     f"{sf_th_row['circ_sqnr_db']:.1f} / {sf_th_row['hyp_exp_sqnr_db']:.1f}",
        "mat_F_sf_pipe_9c":       f"{sf_th_row['circ_sqnr_db']:.1f} / {sf_th_row['hyp_exp_sqnr_db']:.1f}",
    }

    configs = [
        # (tag, label, core_cyc, wrap_cyc)
        ("mat_A_prescaled_cordic", "A: Pre-scaled Unified CORDIC",   21, 22),
        ("mat_B_pwl64_dsp",        "B: PWL-64 (DSP48 + BRAM)",        5,  6),
        ("mat_C_pwl64_nodsp",      "C: PWL-64 (0-DSP, 0-BRAM)",       5,  6),
        ("mat_D_sf_csd_8c",        "D: SF-UHCORDIC (CSD, 8c)",        8,  9),
        ("mat_E_sf_thresh_8c",     "E: SF-UHCORDIC (Thresh, 8c)",     8,  9),
        ("mat_F_sf_pipe_9c",       "F: SF-UHCORDIC (Pipe-Thresh, 9c)",9, 10),
    ]

    rows = []
    for tag, label, core_cyc, wrap_cyc in configs:
        fu = f"{RPT_DIR}/{tag}_fmax_util.rpt"
        ft = f"{RPT_DIR}/{tag}_fmax_timing.rpt"
        fp = f"{RPT_DIR}/{tag}_fmax_power.rpt"
        p100 = f"{RPT_DIR}/{tag}_100mhz_power.rpt"
        if not (os.path.exists(fu) and os.path.exists(ft)):
            continue
        u = parse_util(fu)
        t = parse_timing(ft)
        pf = parse_power(fp) if os.path.exists(fp) else {"Dyn_Power_mW": 0.0}
        p1 = parse_power(p100) if os.path.exists(p100) else {"Dyn_Power_mW": 0.0}

        tclk = t["Period_ns"]
        fmax = t["Fmax_MHz"]
        core_lat_ns = round(core_cyc * tclk, 2)
        adp_clk = round(u["LUTs"] * tclk, 1)
        adp_lat = round(u["LUTs"] * core_lat_ns / 1000.0, 2)  # kLUT*ns
        e_100 = round(p1["Dyn_Power_mW"] / 100.0 * 1000.0, 1) # pJ/op at 100 MHz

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

    if not rows:
        print("No matrix_v2 reports found yet.")
        return

    df = pd.DataFrame(rows)
    df.to_csv(f"{TBL_DIR}/matrix_v2_summary.csv", index=False)
    print(df.to_string(index=False))

    with open(f"{TBL_DIR}/matrix_v2_table.md", "w", encoding="utf-8") as f:
        f.write("# Unified 6-Config Post-Route OOC Comparison on xc7z020clg400-1\n\n")
        f.write(df_to_md(df.drop(columns=["Tag"])) + "\n")

    # Clean, zero-nan IEEE Double-Column LaTeX Table I
    tex = [
        r"\begin{table*}[t]",
        r"\centering",
        r"\caption{Post-Route OOC Comparison on \texttt{xc7z020clg400-1} Under Identical Registered I/O Boundaries ($\mathrm{WNS}\ge 0, \mathrm{WHS}\ge 0$, 16-bit Unified Mode)}",
        r"\label{tab:comparison}",
        r"\footnotesize",
        r"\setlength{\tabcolsep}{3.6pt}",
        r"\begin{tabular}{lcccccccccc}",
        r"\toprule",
        r"Architecture (16-bit) & LUTs & FFs & DSP/BRAM & Core Cyc. & $f_{\max}$ (MHz) & Lat. (ns) & $\mathrm{ADP}_{\text{clk}}$ & $\mathrm{ADP}_{\text{lat}}$ & $P_{100}$ (mW) & SQNR (C/H, dB) \\",
        r"\midrule",
    ]
    for _, r in df.iterrows():
        name = r["Architecture"]
        if "SF-UHCORDIC (Pipe-Thresh" in name or "SF-UHCORDIC (Thresh" in name:
            name = r"\textbf{" + name + "}"
        tex.append(
            f"{name} & {r['LUTs']} & {r['FFs']} & {r['DSP48']}/{r['BRAM']} & {r['Core_Cyc']} & "
            f"{r['Fmax_MHz']:.1f} & {r['Core_Lat_ns']:.1f} & {r['ADP_clk_LUT_ns']:.0f} & "
            f"{r['ADP_lat_kLUT_ns']:.1f} & {r['P_dyn_100MHz_mW']:.1f} & {r['SQNR_C_H_dB']} \\\\"
        )

    # Append verified SOTA literature cleanly (replace any NaN/N/A with '-')
    sota_csv = f"{PAPER_DIR}/sota_literature.csv"
    if os.path.exists(sota_csv):
        sdf = pd.read_csv(sota_csv, keep_default_na=False)
        if len(sdf) > 0:
            tex.append(r"\midrule")
            for _, sr in sdf.iterrows():
                def clean(v):
                    s = str(v).strip()
                    return "--" if s in ("", "N/A", "nan", "NaN", "-") else s
                ref = clean(sr["Paper_Ref"]).replace("_", r"\_")
                dsp_bram = f"{clean(sr['DSP48'])}/{clean(sr['BRAM'])}"
                tex.append(
                    f"{ref} ({clean(sr['Modes_Supported'])}, {clean(sr['FPGA_Device'])}) & "
                    f"{clean(sr['LUTs'])} & {clean(sr['FFs'])} & {dsp_bram} & {clean(sr['Latency_Cycles'])} & "
                    f"{clean(sr['Fmax_MHz'])} & -- & {clean(sr['ADP_LUT_ns'])} & -- & "
                    f"{clean(sr['Power_mW'])} & {clean(sr['Accuracy_Metric'])} \\\\"
                )

    tex += [
        r"\bottomrule",
        r"\multicolumn{11}{l}{\scriptsize $\mathrm{ADP}_{\text{clk}}=\mathrm{LUT}\times T_{\text{clk}}$ (LUT$\cdot$ns); $\mathrm{ADP}_{\text{lat}}=\mathrm{LUT}\times\text{Lat.}$ (kLUT$\cdot$ns); $P_{100}$: SAIF-annotated estimated dynamic power at 100~MHz.}",
        r"\end{tabular}",
        r"\end{table*}",
        "",
    ]
    with open(f"{TBL_DIR}/comparison_table.tex", "w", encoding="utf-8") as f:
        f.write("\n".join(tex))
    print(f"Wrote {TBL_DIR}/comparison_table.tex")


if __name__ == "__main__":
    main()
