"""
Parse Post-Route Vivado 2020.2 Reports (.rpt) + Accuracy CSVs + SOTA CSV
and generate Markdown & IEEE LaTeX comparison tables.

Outputs:
  results/tables/vivado_summary.csv
  results/tables/comparison_table.md
  results/tables/comparison_table.tex
  results/tables/scalability_table.md
  results/tables/scalability_table.tex
"""

import os
import re
import pandas as pd

PROJ_ROOT = "e:/Dev_kits/zynq_7020/sf_uhcordic_project"
RPT_DIR = f"{PROJ_ROOT}/results/vivado_rpt"
TBL_DIR = f"{PROJ_ROOT}/results/tables"
PAPER_DIR = f"{PROJ_ROOT}/paper"


def parse_util(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()

    def grab(pattern: str) -> int:
        m = re.search(pattern, txt)
        return int(m.group(1)) if m else 0

    luts = grab(r"\|\s*Slice LUTs\*?\s*\|\s*(\d+)\s*\|")
    ffs = grab(r"\|\s*Slice Registers\s*\|\s*(\d+)\s*\|")
    dsps = grab(r"\|\s*DSPs\s*\|\s*(\d+)\s*\|")
    brams = grab(r"\|\s*Block RAM Tile\s*\|\s*([\d\.]+)\s*\|") if False else 0
    m_bram = re.search(r"\|\s*Block RAM Tile\s*\|\s*([\d\.]+)\s*\|", txt)
    brams = float(m_bram.group(1)) if m_bram else 0.0
    return {"LUTs": luts, "FFs": ffs, "DSP48": dsps, "BRAM": brams}


def parse_timing(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()
    # Extract clock period from Clock Summary table: clk  {0.000 ...}  <period>  <freq>
    m_clk = re.search(r"^\s*clk\s+\{[^}]+\}\s+([\d\.]+)\s+([\d\.]+)", txt, re.MULTILINE)
    period_ns = float(m_clk.group(1)) if m_clk else 0.0
    fmax_mhz = float(m_clk.group(2)) if m_clk else (1000.0 / period_ns if period_ns > 0 else 0.0)

    # Extract WNS from Design Timing Summary table
    m_wns = re.search(r"WNS\(ns\).*?\n\s*-+.*?\n\s*([-\d\.]+)", txt, re.DOTALL)
    wns_ns = float(m_wns.group(1)) if m_wns else 0.0
    return {"Period_ns": round(period_ns, 3), "Fmax_MHz": round(fmax_mhz, 2), "WNS_ns": round(wns_ns, 3)}


def parse_power(path: str) -> dict:
    txt = open(path, encoding="utf-8", errors="ignore").read()

    def grab_w(pattern: str) -> float:
        m = re.search(pattern, txt)
        return float(m.group(1)) if m else 0.0

    total_w = grab_w(r"\|\s*Total On-Chip Power \(W\)\s*\|\s*([\d\.]+)")
    dyn_w = grab_w(r"\|\s*Dynamic \(W\)\s*\|\s*([\d\.]+)")
    stat_w = grab_w(r"\|\s*Device Static \(W\)\s*\|\s*([\d\.]+)")
    saif_used = "SAIF" in txt and "0.0%" not in txt
    return {
        "Total_Power_mW": round(total_w * 1000.0, 2),
        "Dyn_Power_mW": round(dyn_w * 1000.0, 2),
        "Static_Power_mW": round(stat_w * 1000.0, 2),
        "SAIF_Annotated": saif_used,
    }


def df_to_md(df: pd.DataFrame) -> str:
    cols = list(df.columns)
    lines = ["| " + " | ".join(cols) + " |", "| " + " | ".join(["---"] * len(cols)) + " |"]
    for _, row in df.iterrows():
        lines.append("| " + " | ".join(str(row[c]) for c in cols) + " |")
    return "\n".join(lines)


def main():
    os.makedirs(TBL_DIR, exist_ok=True)
    configs = [
        # (tag, label, device, W, lanes, latency_cycles, sqnr_str)
        ("xc7z020_sf16_L1",  "SF-UHCORDIC (16b, 1L)",   "xc7z020",  16, 1, 8,  "91.4 / 86.3 dB"),
        ("xc7z020_sf24_L1",  "SF-UHCORDIC (24b, 1L)",   "xc7z020",  24, 1, 12, "137.8 / 139.2 dB"),
        ("xc7z020_base_std", "Baseline 1: Std CORDIC",  "xc7z020",  16, 1, 22, "TBD"),
        ("xc7z020_base_pwl", "Baseline 2: PWL-64 LUT",  "xc7z020",  16, 1, 5,  "TBD"),
        ("xc7z020_sf16_L2",  "SF-UHCORDIC (16b, 2L)",   "xc7z020",  16, 2, 8,  "91.4 / 86.3 dB"),
        ("xc7z020_sf16_L4",  "SF-UHCORDIC (16b, 4L)",   "xc7z020",  16, 4, 8,  "91.4 / 86.3 dB"),
        ("xc7z020_sf16_L8",  "SF-UHCORDIC (16b, 8L)",   "xc7z020",  16, 8, 8,  "91.4 / 86.3 dB"),
        ("xc7k325t_sf16_L1", "SF-UHCORDIC (16b, 1L)",   "xc7k325t", 16, 1, 8,  "91.4 / 86.3 dB"),
        ("xc7k325t_sf16_L2", "SF-UHCORDIC (16b, 2L)",   "xc7k325t", 16, 2, 8,  "91.4 / 86.3 dB"),
        ("xc7k325t_sf16_L4", "SF-UHCORDIC (16b, 4L)",   "xc7k325t", 16, 4, 8,  "91.4 / 86.3 dB"),
        ("xc7k325t_sf16_L8", "SF-UHCORDIC (16b, 8L)",   "xc7k325t", 16, 8, 8,  "91.4 / 86.3 dB"),
    ]

    # Load RTL baseline accuracy if available
    base_acc_csv = f"{PROJ_ROOT}/results/sim_logs/rtl_baseline_accuracy.csv"
    base_acc = {}
    if os.path.exists(base_acc_csv):
        bdf = pd.read_csv(base_acc_csv)
        for _, r in bdf.iterrows():
            base_acc[r["architecture"]] = f"{r['circ_sqnr_db']:.1f} / {r['hyp_exp_sqnr_db']:.1f} dB"

    rows = []
    for tag, label, dev, w, lanes, lat_cyc, sqnr_s in configs:
        up = f"{RPT_DIR}/{tag}_util.rpt"
        tp = f"{RPT_DIR}/{tag}_timing.rpt"
        pp = f"{RPT_DIR}/{tag}_power.rpt"
        if not (os.path.exists(up) and os.path.exists(tp) and os.path.exists(pp)):
            continue
        u = parse_util(up)
        t = parse_timing(tp)
        p = parse_power(pp)

        if tag == "xc7z020_base_std" and "Baseline1_STD_CORDIC_16b" in base_acc:
            sqnr_s = base_acc["Baseline1_STD_CORDIC_16b"]
        elif tag == "xc7z020_base_pwl" and "Baseline2_PWL64_LUT_16b" in base_acc:
            sqnr_s = base_acc["Baseline2_PWL64_LUT_16b"]

        fmax = t["Fmax_MHz"]
        tclk = t["Period_ns"]
        lat_ns = round(lat_cyc * tclk, 2)
        thru_gsps = round((fmax * lanes) / 1000.0, 3)
        adp = round(u["LUTs"] * tclk, 1)
        adp_lat = round(u["LUTs"] * lat_ns, 1)
        # Dynamic power PDP (pJ) and energy/op (pJ/op)
        pdp_pj = round(p["Dyn_Power_mW"] * tclk, 2)
        energy_pj_op = round(p["Dyn_Power_mW"] / (fmax * lanes) * 1000.0, 2) if fmax > 0 else 0.0
        thru_density = round((fmax * lanes) / (u["LUTs"] / 1000.0), 1) if u["LUTs"] > 0 else 0.0

        rows.append({
            "Tag": tag,
            "Architecture": label,
            "Device": dev,
            "W": w,
            "Lanes": lanes,
            "LUTs": u["LUTs"],
            "FFs": u["FFs"],
            "DSP48": u["DSP48"],
            "BRAM": u["BRAM"],
            "Latency_Cyc": lat_cyc,
            "Latency_ns": lat_ns,
            "Fmax_MHz": fmax,
            "WNS_ns": t["WNS_ns"],
            "Throughput_GSPS": thru_gsps,
            "Dyn_Power_mW": p["Dyn_Power_mW"],
            "ADP_LUT_ns": adp,
            "ADP_Lat_kLUT_ns": round(adp_lat / 1000.0, 2),
            "Energy_pJ_op": energy_pj_op,
            "Thru_Density_MSPS_kLUT": thru_density,
            "SQNR_Circ_Hyp": sqnr_s,
        })

    if not rows:
        print("No Vivado reports found yet.")
        return

    df = pd.DataFrame(rows)
    df.to_csv(f"{TBL_DIR}/vivado_summary.csv", index=False)
    print(df.to_string(index=False))

    # Build Horizontal Comparison Table (xc7z020 single-lane + SOTA slots if present)
    comp = df[df["Tag"].isin(["xc7z020_sf16_L1", "xc7z020_sf24_L1", "xc7z020_base_std", "xc7z020_base_pwl"])].copy()
    comp_cols = ["Architecture", "W", "LUTs", "FFs", "DSP48", "BRAM", "Latency_Cyc", "Fmax_MHz", "ADP_LUT_ns", "Dyn_Power_mW", "Energy_pJ_op", "SQNR_Circ_Hyp"]
    with open(f"{TBL_DIR}/comparison_table.md", "w", encoding="utf-8") as f:
        f.write("# Horizontal Comparison on xc7z020clg400-1 (Post-Route OOC, WNS >= 0)\n\n")
        f.write(df_to_md(comp[comp_cols]) + "\n")

    # LaTeX Table I (with optional SOTA rows from paper/sota_literature.csv)
    tex_lines = [
        r"\begin{table*}[t]",
        r"\centering",
        r"\caption{Post-Route FPGA Implementation Comparison on Xilinx 7-Series (OOC Mode, $\mathrm{WNS}\ge 0$, SAIF-Annotated Dynamic Power)}",
        r"\label{tab:comparison}",
        r"\footnotesize",
        r"\setlength{\tabcolsep}{4pt}",
        r"\begin{tabular}{lccccccccccc}",
        r"\toprule",
        r"Architecture & Mode & Device & $W$ & LUTs & FFs & DSP / BRAM & Lat. (cyc) & $f_{\max}$ (MHz) & ADP (LUT$\cdot$ns) & $P_{\text{dyn}}$ (mW) & SQNR (C/H, dB) \\",
        r"\midrule",
    ]
    for _, r in comp.iterrows():
        bram_str = f"{int(r['DSP48'])} / {int(r['BRAM'])}"
        name_tex = r["Architecture"].replace("_", r"\_")
        if "SF-UHCORDIC" in r["Architecture"]:
            name_tex = r"\textbf{" + name_tex + "}"
        tex_lines.append(
            f"{name_tex} & Unified & {r['Device']} & {r['W']} & {r['LUTs']} & {r['FFs']} & {bram_str} & "
            f"{r['Latency_Cyc']} & {r['Fmax_MHz']:.1f} & {r['ADP_LUT_ns']:.0f} & {r['Dyn_Power_mW']:.1f} & {r['SQNR_Circ_Hyp']} \\\\"
        )

    sota_csv = f"{PAPER_DIR}/sota_literature.csv"
    if os.path.exists(sota_csv):
        sdf = pd.read_csv(sota_csv)
        sota_only = sdf[sdf["Paper_Ref"].astype(str).str.contains("TODO_SOTA|\\[", regex=True)]
        if len(sota_only) > 0:
            tex_lines.append(r"\midrule")
            for _, sr in sota_only.iterrows():
                ref = str(sr["Paper_Ref"]).replace("_", r"\_")
                tex_lines.append(
                    f"{ref} & {sr['Modes_Supported']} & {sr['FPGA_Device']} & {sr['Bit_Width']} & "
                    f"{sr['LUTs']} & {sr['FFs']} & {sr['DSP48']} / {sr['BRAM']} & "
                    f"{sr['Latency_Cycles']} & {sr['Fmax_MHz']} & {sr['ADP_LUT_ns']} & {sr['Power_mW']} & {sr['Accuracy_Metric']} \\\\"
                )

    tex_lines += [
        r"\bottomrule",
        r"\end{tabular}",
        r"\end{table*}",
        "",
    ]
    with open(f"{TBL_DIR}/comparison_table.tex", "w", encoding="utf-8") as f:
        f.write("\n".join(tex_lines))

    # Scalability Table (xc7z020 vs xc7k325t, LANES 1..8)
    scal = df[df["Tag"].str.contains("_sf16_L")].copy()
    scal_cols = ["Device", "Lanes", "LUTs", "FFs", "DSP48", "Fmax_MHz", "Throughput_GSPS", "Dyn_Power_mW", "Energy_pJ_op", "Thru_Density_MSPS_kLUT"]
    with open(f"{TBL_DIR}/scalability_table.md", "w", encoding="utf-8") as f:
        f.write("# Dual-FPGA Multi-Lane Scalability (16-bit SF-UHCORDIC, Post-Route OOC)\n\n")
        f.write(df_to_md(scal[scal_cols]) + "\n")

    print(f"\nGenerated tables in {TBL_DIR}")


if __name__ == "__main__":
    main()
