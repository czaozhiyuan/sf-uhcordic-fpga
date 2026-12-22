# SF-UHCORDIC: Scaling-Free, Multiplierless Unified Hybrid CORDIC Microarchitecture for FPGAs

A low-latency, zero-DSP48, zero-BRAM unified circular & hyperbolic CORDIC microarchitecture targeting Xilinx 7-Series FPGAs (`xc7z020clg400-1` & `xc7k325tffg900-2`), with full bit-exact Python modeling, Vivado 2020.2 `xsim` verification, Post-Route OOC + SAIF-annotated power benchmarks, real AX7020 silicon ILA validation, and an *IEEE Embedded Systems Letters* (4-page) LaTeX manuscript.

## Key Highlights
- **0 DSP48E1 / 0 BRAM**: Pure distributed LUT6 + FF Verilog-2001 implementation (`use_dsp="no"`, `rom_style="distributed"`).
- **Unified Dual-Mode Datapath**: Single `mode` bit computes $(\cos\theta, \sin\theta)$ over $[-\pi, \pi]$ and block-floating-point $(\cosh r, \sinh r, k)$ for $\exp x, \cosh x, \sinh x$ over $[-8, 8)$ (benchmark $[-4, 4]$).
- **Bit-Exact Silicon & Simulation**:
  - Vivado `xsim`: **0 mismatches** across 10,022 boundary & back-to-back mode-toggling vectors (both 16-bit and 24-bit).
  - Real AX7020 Hardware (ILA capture): **1,016 / 1,016 real silicon samples verified with 0 mismatches** (504 circular + 512 hyperbolic).
- **Accuracy & Downstream Applications (16-bit, 8 cycles)**:
  - Circular SQNR: **91.44 dB** (0.842 LSB MaxAE); Hyperbolic $\exp(x)$ SQNR: **86.34 dB** (24-bit ablation: **137.79 / 139.18 dB**).
  - 1024-pt DDS/FFT: **88.11 dBc SFDR**; Softmax (16-class): **$1.67 \times 10^{-5}$** mean max-prob error; Tanh: **96.26 dB SQNR**.
- **Post-Route FPGA Benchmarks (Vivado 2020.2, OOC, WNS ≥ 0)**:
  - **vs. Unified Pipelined CORDIC (`xc7z020`)**: **-59.4% LUTs** (776 vs. 1,910), **-68.0% FFs**, **0 vs. 2 DSP48**, **2.91× lower latency** (8 vs. 22 cycles), **-61.7% ADP**, **-53.3% SAIF dynamic power** (28 vs. 60 mW).
  - **8-Lane Scalability**: **0.784 GSPS** on `xc7z020` and **1.497 GSPS** on `xc7k325t` with 0 DSP48 / 0 BRAM.

## Repository Structure
- `sim_py/` — Bit-exact integer golden model, Pareto sweep, DSP/AI benchmarks, vector/ROM generators, ILA verifier, and IEEE figure plotting.
- `rtl/` — Verilog-2001 `sf_uhcordic_core.v`, `range_reduction.v`, `sf_uhcordic_array.v`, fair baselines (`baseline_std_cordic.v`, `baseline_pwl_lut.v`), and `fpga_board_top.v`.
- `tb/` — Self-checking testbench (`tb_sf_uhcordic.v`).
- `scripts/` — `run_sim.ps1`, `vivado_impl.tcl`, `sweep_fmax.py`, `parse_reports.py`, `build_ax7020_board.tcl`, `program_and_capture_ila.tcl`.
- `results/` — Simulation CSVs, AX7020 ILA hardware verification report, Post-Route `.rpt` files, Markdown/LaTeX tables, and 300-DPI IEEE figures.
- `paper/` — 4-page *IEEE Embedded Systems Letters* LaTeX manuscript (`manuscript_esl.tex`), outline, and SOTA comparison table.
