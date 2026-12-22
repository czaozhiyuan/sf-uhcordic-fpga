# Outline: IEEE Embedded Systems Letters (4-Page Double-Column Short Paper)

**Working Title**: *SF-UHCORDIC: A Scaling-Free, Multiplierless Unified Hybrid CORDIC Microarchitecture for Low-Latency Edge DSP and AI Acceleration on FPGAs*

**Target Venue**: *IEEE Embedded Systems Letters* (Strict 4-page limit, `IEEEtran` journal/letter two-column format)
**Visual Budget**: **3 Figures + 1 Double-Column Table** (`Fig. 1` Microarchitecture Block Diagram; `Fig. 2` Accuracy Ablation & DSP/AI Benchmarks; `Fig. 3` Dual-FPGA Multi-Lane Scalability; `Table I` Post-Route Comparison with Local Baselines & 2023–2026 SOTA).

---

## Page Budget & Section Plan

### Title, Abstract & Index Terms (0.35 page)
- **Abstract**: State the dual-workload motivation (DSP DDS/FFT + Edge AI Softmax/Tanh), present the key microarchitectural innovations (CSD range reduction, block-float hyperbolic output, LUT6-aligned centered coarse ROM, Radix-4 Booth Z-path-free 2nd-order Taylor micro-rotations with compile-time 2nd-order pruning, and reduced-domain bias-aware rounding), and conclude with 3 hard Post-Route metrics (0 DSP48/0 BRAM, 2.75x latency reduction vs. unified CORDIC, dual-FPGA throughput & ADP/energy gains).
- **Index Terms**: CORDIC, FPGA, multiplierless, scaling-free, hyperbolic functions, Softmax, direct digital synthesis (DDS).

### I. Introduction (0.55 page)
- Motivation: Embedded edge systems increasingly co-execute real-time DSP (DDS/FFT) and neural inference (Softmax/Tanh), requiring unified circular and hyperbolic transcendental engines.
- Pain points of existing architectures:
  1. Conventional unified CORDIC suffers high latency (18–22 cycles), narrow hyperbolic convergence ($[-1.118, 1.118]$), repeated iterations ($i=4, 13$), and DSP-consuming scaling compensation.
  2. Piecewise linear (PWL) LUT architectures rely on DSP48 multipliers and large intercept/slope tables.
- Three concise bulleted contributions (Unified 0-DSP/0-BRAM LUT6 + Radix-4 scaling-free microarchitecture; CSD range reduction + block-float $[-8, 8)$ hyperbolic support; Bit-exact verification, SAIF-annotated Post-Route evaluation on xc7z020 & xc7k325t, and AX7020 on-board validation).

### II. Mathematical Formulation of SF-UHCORDIC (0.85 page)
1. **CSD Range Reduction & Block-Floating-Point Reconstruction**:
   - Circular $\theta \in [-\pi, \pi] \to u = |r| \in [0, \pi/4]$ via 4 threshold comparators;
   - Hyperbolic $x \in [-8, 8) \to k = \operatorname{round}(x/\ln 2)$, $u = |x - k\ln 2| \in [0, \frac{\ln 2}{2}]$ via 6-term CSD approximation of $1/\ln 2$ and exact $k\ln 2$ constant table;
   - Unified even/odd symmetry ($x(-u)=x(u), y(-u)=-y(u)$) and exact block-float reconstruction for $\exp(x), \cosh(x), \sinh(x)$.
2. **Centered Coarse LUT & Radix-4 Z-Path-Free Micro-Rotations**:
   - Centering $\theta_c = (\text{idx} + 0.5)2^{-M}$ halves residual magnitude $|\delta| \le 2^{-(M+1)}$ using a single MSB inverter (zero adders);
   - Radix-4 Booth recoding ($d_k \in \{-2,-1,0,+1,+2\}$ at $j_k = M + 2k$) eliminates Z-path completely;
   - Unified 2nd-order scaling-free Taylor update ($\mu \in \{+1, -1\}$) with exact 3rd-order truncation bound $|\alpha|^3/6$ and 4th-order scaling error bound $\alpha^4/8$, plus compile-time 2nd-order pruning when $2j_k - 1 > F_{\text{int}}$.
3. **Reduced-Domain Error-Bias-Aware Rounding**:
   - Static per-(mode, channel) bias calibration before quadrant/sign inversion (+3.49 dB circular SQNR gain at zero extra cycles).

### III. Low-Complexity Hardware Microarchitecture (0.75 page)
- **Fig. 1 (TikZ / Vector Architecture Block Diagram)**: 8-cycle 16-bit pipeline (2-stage CSD RR -> 1-stage 64x1 LUT6 ROM + Booth Recoder -> 4-stage Radix-4 Micro-Rotation with pruned stages 3–4 -> 1-stage Bias-Aware Rounding & Quadrant Recovery).
- Explain Xilinx 7-Series LUT6 mapping for $M=5$ (`{mode, idx[4:0]}` = 6-bit address -> 1 LUT6/bit, 0 mode MUX, 0 BRAM).
- Multi-lane `LANES = 1, 2, 4, 8` array design and OOC timing isolation.

### IV. Experimental Results & Comparative Analysis (1.15 page)
- **Accuracy & Downstream Applications (Fig. 2)**:
  - 16-bit: 91.44 dB circular (0.842 LSB MaxAE), 86.34 dB hyperbolic $\exp(x)$; 24-bit ablation: 137.79 dB / 139.18 dB.
  - 1024-pt DDS/FFT: 88.11 dBc SFDR, 91.37 dB SQNR.
  - Edge AI: Softmax mean max-prob error $1.7 \times 10^{-5}$ (KL = $6.2 \times 10^{-5}$); Tanh 96.26 dB SQNR.
- **Horizontal Comparison (Table I, Double-Column)**:
  - Post-Route OOC + SAIF-annotated power on `xc7z020`: SF-UHCORDIC (16b/24b) vs. Local Baseline 1 (Std Unified CORDIC) & Baseline 2 (PWL-64) vs. 2023–2026 SOTA (`[TODO_SOTA]` slots).
- **Dual-FPGA Scalability & On-Board Validation (Fig. 3)**:
  - `xc7z020clg400-1` vs. `xc7k325tffg900-2` across `LANES = 1, 2, 4, 8` (Throughput GSPS, Dynamic Power mW, Energy pJ/op).
  - Brief AX7020 ILA hardware verification note.

### V. Conclusion & References (0.35 page)
- 4–5 concise concluding sentences + 12–15 curated IEEE references.
