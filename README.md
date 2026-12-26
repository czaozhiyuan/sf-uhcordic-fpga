# SF-UHCORDIC: A DSP- and BRAM-Free Unified CORDIC With Radix-4 Residual Recoding for Embedded FPGAs

A low-latency, strictly **0-DSP48 / 0-BRAM**, cycle-by-cycle mode-switchable unified circular and hyperbolic CORDIC microarchitecture targeting Xilinx 7-Series FPGAs (`xc7z020clg400-1` & `xc7k325tffg900-2`), audited and upgraded via an end-to-end result-oriented review.

## Unified 6-Config Post-Route OOC Benchmark (`xc7z020clg400-1`, Vivado 2020.2)
All six 16-bit implementations share an identical registered I/O boundary (`ooc_unified_wrapper`, 0 unconstrained inputs), verified Setup (`WNS >= 0`) & Hold (`WHS >= 0`), and SAIF-annotated estimated dynamic power at a common 100 MHz clock ($P_{100}$):

| Architecture (16-bit) | LUTs | FFs | DSP / BRAM | Core Cyc. | $f_{\max}$ (MHz) | Core Lat. (ns) | $\mathrm{ADP}_{\text{clk}}$ | $\mathrm{ADP}_{\text{lat}}$ (kLUT·ns) | $P_{100}$ (mW) | SQNR (C/H, dB) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| A: Pre-scaled Unified CORDIC | 1,910 | 1,113 | 0 / 0 | 21 | 165.0 | 127.3 | 11,575 | 243.1 | 50.0 | 88.29 / 88.26 |
| B: PWL-64 (DSP48 + BRAM) | 460 | 176 | 2 / 1 | 5 | 108.7 | 46.0 | 4,232 | 21.2 | 16.0 | 89.50 / 89.20 |
| C: PWL-64 (0-DSP, 0-BRAM) | 940 | 265 | 0 / 0 | 5 | 107.6 | 46.5 | 8,733 | 43.7 | 26.0 | 89.50 / 89.20 |
| D: SF-UHCORDIC (CSD, 8c) | 772 | 336 | 0 / 0 | 8 | 109.3 | 73.2 | 7,061 | 56.5 | 25.0 | 91.4 / 86.4 |
| **E: SF-UHCORDIC (Thresh, 8c)** | **764** | **334** | **0 / 0** | **8** | **161.1** | **49.7** | **4,742** | **37.9** | **23.0** | **91.41 / 86.37** |
| F: SF-UHCORDIC (Pipe-Thresh, 9c) | 736 | 363 | 0 / 0 | 9 | 161.0 | 55.9 | 4,571 | 41.1 | 25.0 | 91.4 / 86.4 |

## Key Verified Results
- **vs. Pre-scaled 0-DSP Unified CORDIC (A)**: **-60.0% LUTs**, **-70.0% FFs**, **2.56× lower latency**, **-59.0% $\mathrm{ADP}_{\text{clk}}$**, **6.41× better $\mathrm{ADP}_{\text{lat}}$**, **-54.0% 100 MHz estimated dynamic power**, and **+3.12 dB** higher circular SQNR.
- **vs. Same-Constraint 0-DSP / 0-BRAM PWL-64 (C)**: **-18.7% LUTs**, **+49.7% higher $f_{\max}$**, **-45.7% $\mathrm{ADP}_{\text{clk}}$**, **-13.1% $\mathrm{ADP}_{\text{lat}}$**, lower 100 MHz power (23 vs. 26 mW), and **+1.91 dB** higher circular SQNR.
- **Exhaustive 91,271-Code Real-RTL Verification**: All 65,536 Q4.12 hyperbolic codes satisfy exact nearest-integer $k$ (`0` violations, $\max|\hat{r}|=0.346573 \le \frac{\ln 2}{2}+2^{-18}$); all 25,735 Q4.12 circular codes achieve **91.41 dB SQNR** and **0.954 LSB MaxAE (< 1 LSB)**; Vivado `xsim` verifies **91,271 / 91,271 real-RTL codes with 0 mismatches**.
- **Real AX7020 Silicon Validation (Config E)**: Bitstream SHA256 `0B54F5BCBB9136A514FF2EC89692D5DE69A346880AEC97AFC9A829F24DFF1E34` flashed via Digilent JTAG (`hw_ila_1`, 50 MHz), verifying **1,016 / 1,016 aligned silicon samples** (including all 24 positive/negative ceiling-threshold boundary pairs, extremes, quadrant boundaries, and mode toggling) with **0 hardware mismatches**.
