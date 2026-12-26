"""
Bit-Exact Silicon Verification of Real AX7020 ILA Capture (`ax7020_ila_capture.csv`).

Unpacks all probed signals from the 1024-sample Vivado ILA capture,
aligns the 8-cycle pipeline latency between input (dbg_mode_in, dbg_theta_in)
and output (dbg_x_out, dbg_y_out, dbg_exp_k_out), and verifies every real
hardware sample against SFUHCordicModel.evaluate_int().
"""

import csv
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from golden_model import SFUHCordicConfig, SFUHCordicModel, calibrate_bias, to_signed


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    csv_path = os.path.join(root, "results", "sim_logs", "ax7020_ila_capture.csv")
    out_txt = os.path.join(root, "results", "sim_logs", "ax7020_hw_verify.txt")

    cfg = calibrate_bias(
        SFUHCordicConfig(
            data_width=16, in_frac_bits=12, out_frac_bits=14,
            M=5, K=4, guard_bits=3, scheme="radix4_sd",
            rr_mode="threshold", round_mode="bias_aware"
        ),
        n_samples=4096,
    )
    model = SFUHCordicModel(cfg)

    samples = []
    with open(csv_path, "r", encoding="utf-8") as f:
        reader = csv.DictReader(f)
        for row in reader:
            # Skip the Radix metadata row
            if not row["Sample in Buffer"].isdigit():
                continue
            v_in  = int(row["dbg_valid_in"], 16)
            m_in  = int(row["dbg_mode_in"], 16)
            th_hi = int(row["dbg_theta_in_2[15:10]"], 16)
            th_md = int(row["dbg_theta_in[9:1]"], 16)
            th_lo = int(row["dbg_theta_in_1[0:0]"], 16)
            theta = to_signed((th_hi << 10) | (th_md << 1) | th_lo, 16)

            v_out = int(row["dbg_valid_out"], 16)
            x_hi  = int(row["dbg_x_out_2[15:10]"], 16)
            x_md  = int(row["dbg_x_out[9:1]"], 16)
            x_lo  = int(row["dbg_x_out_1[0:0]"], 16)
            x_out = to_signed((x_hi << 10) | (x_md << 1) | x_lo, 16)

            y_hi  = int(row["dbg_y_out_2[15:10]"], 16)
            y_md  = int(row["dbg_y_out[9:1]"], 16)
            y_lo  = int(row["dbg_y_out_1[0:0]"], 16)
            y_out = to_signed((y_hi << 10) | (y_md << 1) | y_lo, 16)

            exp_k = to_signed(int(row["dbg_exp_k_out[4:0]"], 16), 5)
            samples.append((v_in, m_in, theta, v_out, x_out, y_out, exp_k))

    LATENCY = 8
    total_checked = 0
    circ_cnt = 0
    hyp_cnt = 0
    mismatches = 0
    mismatch_logs = []

    for i in range(len(samples) - LATENCY):
        v_in, m_in, theta, _, _, _, _ = samples[i]
        _, _, _, v_out, x_hw, y_hw, k_hw = samples[i + LATENCY]
        if v_in == 1 and v_out == 1:
            x_exp, y_exp, k_exp = model.evaluate_int(theta, m_in)
            total_checked += 1
            if m_in == 0:
                circ_cnt += 1
            else:
                hyp_cnt += 1
            if (x_hw != x_exp) or (y_hw != y_exp) or (k_hw != k_exp):
                mismatches += 1
                if len(mismatch_logs) < 10:
                    mismatch_logs.append(
                        f"  sample={i} mode={m_in} th={theta}: HW=({x_hw},{y_hw},{k_hw}) vs EXP=({x_exp},{y_exp},{k_exp})"
                    )

    report_lines = [
        "================================================================",
        "AX7020 (xc7z020clg400-1) REAL SILICON ILA VERIFICATION REPORT",
        "================================================================",
        "JTAG Target        : localhost:3121/xilinx_tcf/Digilent/210512180081",
        "FPGA Device        : xc7z020_1 (50 MHz onboard oscillator)",
        "ILA Core           : hw_ila_1 (1024-sample capture buffer)",
        f"Pipeline Latency   : {LATENCY} clock cycles",
        f"Total Checked      : {total_checked} samples",
        f"  Circular Mode    : {circ_cnt} samples ([-pi, +pi] sweep)",
        f"  Hyperbolic Mode  : {hyp_cnt} samples ([-4, +4] sweep)",
        f"Hardware Mismatches: {mismatches}",
        f"Status             : {'PASS (100% BIT-EXACT ON REAL SILICON!)' if mismatches == 0 and total_checked > 0 else 'FAIL'}",
        "================================================================",
    ]
    if mismatch_logs:
        report_lines.append("First mismatches:")
        report_lines.extend(mismatch_logs)

    report = "\n".join(report_lines) + "\n"
    with open(out_txt, "w", encoding="utf-8") as f:
        f.write(report)
    print(report)


if __name__ == "__main__":
    main()
