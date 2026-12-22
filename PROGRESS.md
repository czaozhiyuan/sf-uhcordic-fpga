# PROGRESS.md: SF-UHCORDIC Project Execution Log

## Phase 1: Environment, Mathematical Modeling & Pareto Sweep (COMPLETED)
- **Toolchain Detected**:
  - Python: `F:\python\python3.11.9\python.exe` (`numpy`, `scipy`, `matplotlib`, `pandas`, `pyyaml` all available)
  - Vivado: `F:\Xilinx\Vivado\2020.2\bin\vivado.bat` (`xvlog`, `xelab`, `xsim` available)
  - Git: `git 2.51.0` initialized in `e:\Dev_kits\zynq_7020\sf_uhcordic_project`
- **Key Architectural Decisions Locked**:
  - **Input Format**: Signed `Q4.(W-4)` (`Q4.12` for 16-bit, `Q4.20` for 24-bit), natively covering circular $[-\pi, \pi]$ and hyperbolic $[-8, +8)$ (including $[-4, 4]$ benchmark and Softmax underflow range) with identical port format.
  - **Hyperbolic Output Format**: Block floating-point (`Q2.(W-2)` mantissa $(\cosh r, \sinh r)$ + 5-bit signed shift exponent $k \in [-12, 11]$), with exact reconstruction for $\exp(x)$, $\cosh(x)$, $\sinh(x)$.
  - **Optimal 16-bit Config**: `radix4_sd`, $M=5$ (64-entry dual-mode LUT = **1 LUT6 per bit**), $K=4$ stages, $G=3$ guard bits, Error-Bias-Aware Rounding (`bias_cx=-1, bias_cy=-1, bias_hx=0, bias_hy=0`).
    - Circular SQNR: **91.44 dB** (MaxAE = **0.842 LSB**, +3.49 dB gain from bias-aware rounding)
    - Hyperbolic Mantissa SQNR: **87.28 dB**; Reconstructed $\exp(x)$ SQNR: **86.34 dB**; $\cosh/\sinh$ SQNR: **86.33 dB**
  - **Optimal 24-bit Ablation Config**: `radix4_sd`, $M=6$ (128-entry dual-mode LUT), $K=8$, $G=4$.
    - Circular SQNR: **137.79 dB** (MaxAE = **1.281 LSB**); Hyperbolic $\exp(x)$ SQNR: **139.18 dB**
- **Downstream Application Benchmarks (16-bit)**:
  - 1024-pt DDS/FFT (prime bin 23): **SFDR = 88.11 dBc**, **SQNR = 91.37 dB**
  - Softmax (1000 × 16-class logits): Worst Max Prob Err = **4.05e-4**, Mean Max Prob Err = **1.7e-5**, Mean L1 = **5.4e-5**, Mean KL Div = **6.2e-5**
  - Tanh (4096 pts on $[-4, 4]$): MaxAE = **5.8e-5**, MAE = **8.0e-6**, **SQNR = 96.26 dB**
- **Test Vectors Generated**: 10,022 vectors each for 16-bit and 24-bit (boundary + back-to-back random `mode` toggling).
