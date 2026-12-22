# SF-UHCORDIC: A DSP- and BRAM-Free Unified CORDIC With Radix-4 Residual Recoding for Embedded FPGAs

A low-latency, strictly **0-DSP48 / 0-BRAM**, cycle-by-cycle mode-switchable unified circular and hyperbolic CORDIC microarchitecture targeting Xilinx 7-Series FPGAs (`xc7z020clg400-1` & `xc7k325tffg900-2`), audited and upgraded via an end-to-end result-oriented review.

## Unified 6-Config Post-Route OOC Benchmark (`xc7z020clg400-1`, Vivado 2020.2)
All six 16-bit implementations share an identical registered I/O boundary (`ooc_unified_wrapper`, 0 unconstrained inputs), verified Setup (`WNS >= 0`) & Hold (`WHS >= 0`), and SAIF-annotated estimated dynamic power at a common 100 MHz clock ($P_{100}$):

| Architecture (16-bit) | LUTs | FFs | DSP / BRAM | Core Cyc. | $f_{\max}$ (MHz) | Core Lat. (ns) | $\mathrm{ADP}_{\text{clk}}$ | $\mathrm{ADP}_{\text{lat}}$ (kLUT·ns) | $P_{100}$ (mW) | SQNR (C/H, dB) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| A: Pre-scaled Unified CORDIC | 1,924 | 1,115 | 0 / 0 | 21 | 165.0 | 127.3 | 11,659 | 244.9 | 51.0 | 88.3 / 87.9 |
| B: PWL-64 (DSP48 + BRAM) | 462 | 179 | 2 / 1 | 5 | 110.0 | 45.5 | 4,201 | 21.0 | 15.0 | 89.5 / 89.3 |
| C: PWL-64 (0-DSP, 0-BRAM) | 944 | 269 | 0 / 0 | 5 | 107.6 | 46.5 | 8,770 | 43.9 | 26.0 | 89.5 / 89.3 |
| D: SF-UHCORDIC (CSD, 8c) | 772 | 336 | 0 / 0 | 8 | 109.3 | 73.2 | 7,061 | 56.5 | 25.0 | 91.4 / 86.4 |
| **E: SF-UHCORDIC (Thresh, 8c)** | **768** | **336** | **0 / 0** | **8** | **161.1** | **49.7** | **4,767** | **38.1** | **24.0** | **91.4 / 86.4** |
| F: SF-UHCORDIC (Pipe-Thresh, 9c) | 736 | 363 | 0 / 0 | 9 | 161.0 | 55.9 | 4,571 | 41.1 | 25.0 | 91.4 / 86.4 |

## Key Verified Results
- **vs. Strong Pre-scaled 0-DSP Unified CORDIC (A)**: **-60.1% LUTs**, **-69.9% FFs**, **2.56× lower latency**, **-59.1% $\mathrm{ADP}_{\text{clk}}$**, **6.42× better $\mathrm{ADP}_{\text{lat}}$**, **-52.9% 100 MHz SAIF power**, and **+3.1 dB** higher circular SQNR.
- **vs. Same-Constraint 0-DSP / 0-BRAM PWL-64 (C)**: **-18.6% LUTs**, **+49.7% higher $f_{\max}$**, **-45.6% $\mathrm{ADP}_{\text{clk}}$**, **-13.0% $\mathrm{ADP}_{\text{lat}}$**, lower 100 MHz power (24 vs. 26 mW), and **+1.9 dB** higher circular SQNR.
- **Exhaustive 16-bit Accuracy**: All 65,536 Q4.12 hyperbolic codes satisfy $|r| \le \frac{\ln 2}{2} + \frac{1}{2}\mathrm{LSB}_{\text{in}}$ with **0 violations**; all 25,735 Q4.12 circular codes achieve **91.41 dB SQNR** and **0.954 LSB MaxAE (< 1 LSB)**.
- **Bit-Exact Simulation & Real AX7020 Silicon**:
  - Vivado `xsim`: **0 mismatches** across 10,022 mode-toggling vectors (Configs D, E, F).
  - Real AX7020 Board (`hw_ila_1`, 50 MHz): **1,016 / 1,016 aligned silicon samples verified with 0 mismatches**.
