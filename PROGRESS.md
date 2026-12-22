# PROGRESS.md: SF-UHCORDIC Project Execution Log

## Phase 1: Environment, Mathematical Modeling & Pareto Sweep (COMPLETED)
- **Toolchain**: Python `F:\python\python3.11.9\python.exe`, Vivado `2020.2`, Git `2.51.0`.
- **16-bit Main Config**: `radix4_sd`, $M=5$ (64-entry LUT6 dual-mode ROM), $K=4$, $G=3$, Bias-Aware Rounding (`bias_cx=-1, bias_cy=-1, bias_hx=0, bias_hy=0`).
  - Circular SQNR: **91.44 dB** (MaxAE **0.842 LSB**, +3.49 dB gain from bias-aware rounding).
  - Hyperbolic $\exp(x)$ SQNR: **86.34 dB** (Mantissa **87.28 dB**; $\cosh/\sinh$ **86.33 dB**).
- **24-bit Ablation Config**: `radix4_sd`, $M=6$, $K=8$, $G=4$ -> Circular **137.79 dB**, Hyperbolic $\exp(x)$ **139.18 dB**.
- **Downstream Benchmarks (16-bit)**:
  - 1024-pt DDS/FFT (prime bin 23): **SFDR = 88.11 dBc**, **SQNR = 91.37 dB**.
  - Softmax (1000 × 16-class): Mean Max Prob Err **1.67e-5** (Worst **4.05e-4**), Mean KL Div **6.2e-5**.
  - Tanh ($[-4, 4]$): **SQNR = 96.26 dB**, MaxAE **5.8e-5**.

## Phase 2 & 3: RTL Implementation & Bit-Exact Verification (COMPLETED)
- Pure Verilog-2001 modules: `range_reduction.v` (2 cyc CSD), `sf_uhcordic_core.v` (16b: 8 cyc / 24b: 12 cyc), `sf_uhcordic_array.v` (`LANES=1,2,4,8`), `baseline_std_cordic.v` (22 cyc, unified), `baseline_pwl_lut.v` (5 cyc, 64-seg unified).
- Vivado `xsim` verification across **10,022** boundary + back-to-back random `mode`-toggling vectors:
  - **SF-UHCORDIC 16-bit**: **0 mismatches (100% bit-exact)**
  - **SF-UHCORDIC 24-bit**: **0 mismatches (100% bit-exact)**
  - Exported `sim_activity.saif` for Post-Route SAIF-annotated power analysis.
- RTL Baseline Accuracy (10,022 vectors):
  - Baseline 1 (Std Unified CORDIC): Circ **89.46 dB** / Hyp $\exp$ **88.64 dB**
  - Baseline 2 (PWL-64 LUT): Circ **89.52 dB** / Hyp $\exp$ **89.26 dB**

## Phase 4: Vivado 2020.2 Post-Route OOC Implementation & Dual-FPGA Sweep (COMPLETED)
All 11 configurations completed full `synth_design -> opt_design -> place_design -> route_design` in OOC mode with **WNS >= 0.000 ns**; all SF-UHCORDIC configs strictly achieved **DSP48E1 = 0, BRAM = 0**.

| Config | Device | W | Lanes | LUTs | FFs | DSP / BRAM | Lat (cyc) | fmax (MHz) | WNS (ns) | Thru (GSPS) | Dyn Pwr (mW) | ADP (LUT·ns) | Energy (pJ/op) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| **SF-UHCORDIC (16b, 1L)** | xc7z020 | 16 | 1 | **776** | **336** | **0 / 0** | **8** | **112.12** | +0.067 | 0.112 | **28.0** | **6921** | **249.7** |
| **SF-UHCORDIC (24b, 1L)** | xc7z020 | 24 | 1 | **1696** | **730** | **0 / 0** | **12** | **104.31** | +0.135 | 0.104 | **67.0** | **16260** | **642.3** |
| Baseline 1: Std CORDIC | xc7z020 | 16 | 1 | 1910 | 1049 | 2 / 0 | 22 | 105.81 | +0.069 | 0.106 | 60.0 | 18051 | 567.1 |
| Baseline 2: PWL-64 LUT | xc7z020 | 16 | 1 | 460 | 146 | 2 / 1 | 5 | 109.64 | +0.021 | 0.110 | 18.0 | 4196 | 164.2 |
| SF-UHCORDIC (16b, 2L) | xc7z020 | 16 | 2 | 1536 | 664 | 0 / 0 | 8 | 108.48 | +0.055 | 0.217 | 57.0 | 14159 | 262.7 |
| SF-UHCORDIC (16b, 4L) | xc7z020 | 16 | 4 | 3074 | 1320 | 0 / 0 | 8 | 107.34 | +0.002 | 0.429 | 101.0 | 28637 | 235.2 |
| SF-UHCORDIC (16b, 8L) | xc7z020 | 16 | 8 | 6119 | 2632 | 0 / 0 | 8 | 98.04 | +0.097 | **0.784** | 183.0 | 62414 | 233.3 |
| SF-UHCORDIC (16b, 1L) | xc7k325t | 16 | 1 | 764 | 336 | 0 / 0 | 8 | 192.64 | +0.345 | 0.193 | 49.0 | 3966 | 254.4 |
| SF-UHCORDIC (16b, 2L) | xc7k325t | 16 | 2 | 1523 | 664 | 0 / 0 | 8 | 199.76 | +0.190 | 0.400 | 105.0 | 7624 | 262.8 |
| SF-UHCORDIC (16b, 4L) | xc7k325t | 16 | 4 | 3066 | 1320 | 0 / 0 | 8 | 193.01 | +0.062 | 0.772 | 187.0 | 15885 | 242.2 |
| SF-UHCORDIC (16b, 8L) | xc7k325t | 16 | 8 | 6094 | 2632 | 0 / 0 | 8 | 187.09 | +0.171 | **1.497** | 359.0 | 32572 | 239.9 |

## Phase 7 (Post-Astra 6.3 Review Overhaul): 6-Config Unified Matrix & Paper Refactor (COMPLETED)
- **Exact 12-Comparator Threshold Range Reduction (`k in [-12, +12]`)**: Eliminated 100% of hyperbolic residual counterexamples across all 65,536 Q4.12 codes (`exceed_full: 216 -> 0`, `max |r| = 0.346687`).
- **Exhaustive 16-bit 3-Way Rounding Ablation (25,735 Circular Codes)**: `Trunc (87.87 dB, 1.134 LSB)` -> `Nearest (90.59 dB, 1.106 LSB)` -> `Bias-Aware (91.41 dB, 0.954 LSB < 1 LSB, +0.82 dB net over nearest)`.
- **Unified 6-Config Post-Route OOC Matrix (`xc7z020clg400-1`, identical `ooc_unified_wrapper`, Setup+Hold verified, 100 MHz SAIF power)**:
  - **Config E (`SF-UHCORDIC Thresh 8c`)**: **768 LUTs, 336 FFs, 0 DSP, 0 BRAM, 8 core cyc, 161.11 MHz (49.66 ns), ADP_clk = 4,767, ADP_lat = 38.14 kLUT·ns, P_100 = 24.0 mW**.
  - Beats strong **Config A (`Pre-scaled 0-DSP Unified CORDIC`)** by **-60.1% LUTs, -69.9% FFs, 2.56× lower latency, -59.1% ADP_clk, -52.9% 100 MHz power**.
  - Beats same-constraint **Config C (`0-DSP/0-BRAM PWL-64`)** by **-18.6% LUTs, +49.7% fmax, -45.6% ADP_clk, -13.0% ADP_lat, lower 100 MHz power (24 vs 26 mW)**.
- **Astra 6.3 Verified SOTA Curation**: 5 verified 2016–2025 IEEE/MDPI papers (`aggarwal2016`, `tang2020`, `qin2022`, `verma2023`, `paramasivam2025`) integrated with zero `nan` and full in-text `\cite{}`.
- **Refactored 4-Page IEEE ESL Manuscript & Fig. 2**: Tightened to Fig. 1 + Fig. 2 + Table I under new focused title (*A DSP- and BRAM-Free Unified CORDIC With Radix-4 Residual Recoding for Embedded FPGAs*).
