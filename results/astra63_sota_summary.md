已完成联网检索，筛选了 **5 篇 2016–2025 年 IEEE / MDPI 论文**，并直接更新以下文件：

- [sota_literature.csv](paper/sota_literature.csv)
- [sota_references.txt](paper/sota_references.txt)

| 文献 | 研究方向 | 已核实的主要数据 |
|---|---|---|
| [Aggarwal 2016](https://doi.org/10.1109/TVLSI.2015.2445855) | 圆周/双曲可重构 | 架构参照 |
| [Tang 2020](https://doi.org/10.3390/electronics9091521) | 圆周 NR-8 | 16 bit、300 LUT、98 FF、5 DSP、3 cycles、31 mW 动态功耗 |
| [Qin 2022](https://doi.org/10.3390/s22197489) | 圆周/双曲 RDP | 16 bit、Kintex-7、6 cycles、28 mW |
| [Verma 2023](https://doi.org/10.1109/TVLSI.2023.3281078) | 免缩放双曲 | ZedBoard、四级折叠流水线 |
| [Paramasivam 2025](https://doi.org/10.1109/ACCESS.2025.3530684) | 免缩放圆周旋转 | 16 bit、XC7Z045 |

**严格保留证据边界：**

- 未核实的数据统一填 `-`。
- 工作时钟未作为 Fmax，因此本轮 ADP 和吞吐密度均留空。
- 每篇均附 IEEE `\bibitem`、DOI、来源及数据提取说明。
- 已通过 CSV 14 列完整性、引用键一致性及 Git 差异检查。

仅修改指定的两个文件，未修改论文正文及 RTL。