# Horizontal Comparison on xc7z020clg400-1 (Post-Route OOC, WNS >= 0)

| Architecture | W | LUTs | FFs | DSP48 | BRAM | Latency_Cyc | Fmax_MHz | ADP_LUT_ns | Dyn_Power_mW | Energy_pJ_op | SQNR_Circ_Hyp |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SF-UHCORDIC (16b, 1L) | 16 | 776 | 336 | 0 | 0.0 | 8 | 112.12 | 6921.1 | 28.0 | 249.73 | 91.4 / 86.3 dB |
| SF-UHCORDIC (24b, 1L) | 24 | 1696 | 730 | 0 | 0.0 | 12 | 104.31 | 16259.6 | 67.0 | 642.32 | 137.8 / 139.2 dB |
| Baseline 1: Std CORDIC | 16 | 1910 | 1049 | 2 | 0.0 | 22 | 105.81 | 18051.4 | 60.0 | 567.05 | 89.5 / 88.6 dB |
| Baseline 2: PWL-64 LUT | 16 | 460 | 146 | 2 | 1.0 | 5 | 109.64 | 4195.7 | 18.0 | 164.17 | 89.5 / 89.3 dB |
