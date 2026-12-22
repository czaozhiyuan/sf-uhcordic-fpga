# TASK_SPEC.md: 低延迟免缩放统一混合 CORDIC 微架构（SF-UHCORDIC）设计与双板评估

> **定位与执行原则**：本文件作为研究背景、技术规范与建议蓝图，**以产出一篇可投稿 SCI 三/四区（首选 *IEEE Embedded Systems Letters* 4 页双栏短文，备选 *CSSP* / *Integration* / *Electronics*）的高质量工程论文及全套可复现实验数据为最终导向**。
> * **过程自主权**：Agent 可依据实验结果自主调整迭代节奏、算法细节与工程实现，不必死板卡在阶段门禁；仅在重大架构路线变更、真机板级参数确认或最终成稿前同步用户。
> * **协作分工**：代码实现、批量脚本与自动化实验可自由调用本机 ChatGPT / Codex（及 Astra 6.3）分担；核心微架构定稿、出版级绘图与论文撰写由主 Agent 完成。
> * **环境与版本控制**：新建独立项目目录 `e:\Dev_kits\zynq_7020\sf_uhcordic_project\` 并初始化 Git 仓库同步版本；**优先复用本机已有的 Vivado / Vitis 2020.2、Python 与 Git 环境，尽量不新装软件**。

---

## 1. 项目目标与研究设定

设计并验证一种面向 FPGA 的**低延迟、零乘法器、免缩放因子补偿的统一混合 CORDIC 微架构（Scaling-Free Unified Hybrid CORDIC, SF-UHCORDIC）**，产出可直接支撑 *IEEE Embedded Systems Letters*（4 页双栏）的全套 RTL/仿真代码、比特精确验证日志、双平台 Vivado 布局布线与 SAIF 功耗报告、出版级图表及可编译 LaTeX 论文。

### 核心创新点与数学修正（必须准确体现在架构、代码与论文中）
1. **圆周/双曲统一无乘法器数据通路**：
   - 通过单比特模式信号 `mode`（`0`=圆周模式输出 $\cos\theta, \sin\theta$；`1`=双曲模式输出 $\exp\theta$ 及可重构的 $\cosh\theta, \sinh\theta$）复用同一套移位加减逻辑。
   - 显式施加 `(* use_dsp = "no" *)` 与 `(* rom_style = "distributed" *)`，**严格实现 0 个 DSP48E1 与 0 个 BRAM 消耗**（纯分布式 LUT + FF）。
2. **CSD 前端范围规约 + 块浮点双曲输出（解决动态范围与精度矛盾）**：
   - **圆周模式**覆盖全象限 $\theta \in [-\pi, \pi]$（弧度制输入），规约至第一卦限 $[0, \pi/4]$ 或 $[-\pi/4, \pi/4]$，输出 16-bit Q2.14 格式 $(\cos\theta, \sin\theta)$。
   - **双曲模式**覆盖 $x \in [-4, 4]$，通过 $k = \operatorname{round}(x / \ln 2)$、$r = x - k\ln 2 \in [-\frac{\ln 2}{2}, \frac{\ln 2}{2}]$ 规约（前端常系数 $1/\ln 2, \ln 2, 2/\pi, \pi/2$ 均采用 **CSD 移位加**实现，确保全路径 0 DSP48）。
   - **无溢出输出格式**：核心先输出规约域 $(\cosh r, \sinh r)$，并采用**块浮点形式（16-bit Q2.14 尾数 + 4-bit 有符号移位指数 $k$）**输出 $\exp(x) = 2^k (\cosh r + \sinh r)$；需要 $\cosh x, \sinh x$ 时基于 $e^r = \cosh r + \sinh r$ 与 $e^{-r} = \cosh r - \sinh r$ 按精确关系重构：
     $$\cosh(x) = \frac{1}{2}\left(2^k e^r + 2^{-k} e^{-r}\right), \quad \sinh(x) = \frac{1}{2}\left(2^k e^r - 2^{-k} e^{-r}\right)$$
     从而在 $[-4, 4]$ 全域避免 Q2.14 溢出，保持 $\ge 70\text{ dB}$ 有效 SQNR。
3. **粗分段 LUT + 高基/混合免缩放二阶泰勒微旋转 + Z 通路消除**：
   - 将规约后的输入角拆分为高 $M$ 位粗角 $\theta_c$ 与低位有符号残差角 $\delta$（16-bit 目标下 $M \in \{4, 5, 6\}$）。第 1 级分布式查找表直接输出初值 $(x_0, y_0) = (\cos\theta_c, \sin\theta_c)$ 或 $(\cosh\theta_c, \sinh\theta_c)$，彻底规避传统双曲 CORDIC 收敛域受限与重复迭代（$i=4, 13$）问题。
   - **微旋转编码与级数可行性**：为在 $M \le 6$、微旋转级数 $K \le 4$ 下轻松达到 $>75\text{ dB}$ SQNR（同时支撑 24-bit 扩展），Phase 1 联合寻优两种低延迟方案并择优固化：
     - **方案 A（Radix-4 Booth / SD 编码）**：每级消除 2 bit 残差（$d_j \in \{-2, -1, 0, +1, +2\}$），仅需 $K = 3\text{–}4$ 级即可覆盖至 $2^{-14}$；
     - **方案 B（Radix-2 微旋转 + 末级无乘法一阶线性尾项）**：前 $K-1$ 级执行 Radix-2 二阶泰勒旋转，末级对极小残差 $\delta_{\text{rem}}$ 以小位宽移位加直接完成一阶修正 $(x - \mu y \cdot \delta_{\text{rem}}, \; y + x \cdot \delta_{\text{rem}})$。
   - **二阶免缩放微旋转公式与正确的 Z 通路消除误差界**：
     - 对单步精确二进制旋转角 $\alpha = d_j 2^{-j}$，采用二阶泰勒展开：
       $$x_{j+1} = x_j - \mu \cdot \frac{\alpha^2}{2} x_j - \mu \cdot \alpha y_j, \qquad y_{j+1} = y_j - \mu \cdot \frac{\alpha^2}{2} y_j + \alpha x_j$$
       其中圆周模式 $\mu = +1$，双曲模式 $\mu = -1$；当 $\frac{\alpha^2}{2}$ 移位量超过内部小数位宽加保护位宽时自动裁剪二阶项。
     - **理论误差界（用于论文 Section II）**：由于每步旋转角即为精确二进制权重 $\alpha = d_j 2^{-j}$（而非传统 CORDIC 的 $\arctan(2^{-j})$），因此无需 Z 角度迭代通路；精度由**三阶泰勒截断余项** $|\sin\alpha - \alpha| \le |\alpha|^3 / 6$ 与**四阶免缩放模长误差** $|\sqrt{(1 - \alpha^2/2)^2 + \alpha^2} - 1| \approx \alpha^4 / 8$ 严格界定。当起始索引 $j \ge M$ 使得该误差小于 $\text{LSB}/2$ 时，即可免去缩放补偿。
4. **规约域误差偏置感知舍入（Error-Bias-Aware Rounding）**：
   - 作为精细化定点优化技巧，在**规约域内、全象限符号翻转之前**，按模式（圆周/双曲）与通道（$x/y$）分别统计多级算术右移截断的累积偏置，注入零额外流水线级数的静态偏置常量，进一步提升输出 SQNR。
5. **高低端 FPGA 多通道并行可扩展性**：
   - 支持参数化通道数 `LANES = 1, 2, 4, 8`，在边缘低端芯片（`xc7z020`）与中端高性能芯片（`xc7k325t`）上统一 OOC 口径实测面积、$f_{\max}$、总吞吐率与功耗折中曲线。

---

## 2. 运行环境与目标硬件配置

* **操作系统与工具链**：Windows 10/11（PowerShell + 本机已有 Python 3.x + Git，不新增重型依赖；核心 Python 库：`numpy`, `scipy`, `matplotlib`, `pandas`, `pyyaml`）。
* **EDA 工具**：优先使用本机已安装的 **Xilinx Vivado / Vitis 2020.2**（Non-Project Batch Tcl 模式：`vivado -mode batch -source <script.tcl>`，仿真优先使用 Vivado 2020.2 自带 `xsim`）。
* **目标 FPGA 器件**：
  - 边缘基准平台：`xc7z020clg400-1`（AX7020，上板时钟/复位/引脚约束从 `e:\Dev_kits\zynq_7020\AX7020_docs\` 提取）
  - 高吞吐扩展平台：`xc7k325tffg900-2`
* **硬件位宽与消融规格**：
  - **主配置（16-bit）**：输入 16-bit、圆周输出 16-bit Q2.14、双曲输出 16-bit Q2.14 尾数 + 4-bit 指数 $k$，内部带可配置保护位 `GUARD_BITS`。
  - **高精度消融配置（24-bit）**：单独匹配与 24-bit 目标精度相称的 $(M, K, G)$ 参数（避免位宽拉宽但算法截断精度停留在 12-bit 的无效消融）。

---

## 3. 工作区目录结构与 Git 管理

在 `e:\Dev_kits\zynq_7020\sf_uhcordic_project\` 新建独立项目并初始化 Git 仓库（配置 `.gitignore` 忽略 `.dcp`、Vivado 临时目录、仿真大日志等二进制缓存）：

```text
e:\Dev_kits\zynq_7020\sf_uhcordic_project\
├── .gitignore                   # 忽略 Vivado 临时文件、.dcp、.wdb、__pycache__ 等
├── TASK_SPEC.md                 # 本任务书副本（同步维护）
├── config.yaml                  # 全局参数（Vivado 2020.2 路径、器件型号、位宽、测试点数）
├── PROGRESS.md                  # 里程碑进度、实测数据快照与决策记录
├── constraints/
│   ├── ax7020_top.xdc           # AX7020 真机时钟/复位/引脚约束（源自 AX7020_docs）
│   └── ooc_timing.xdc           # 统一 OOC 评估时钟模板
├── sim_py/
│   ├── golden_model.py          # 双精度浮点参考 + 比特精确（Bit-Exact）纯整数定点模型
│   ├── param_sweep.py           # 方案 A/B、M/K/G 与偏置补偿帕累托寻优（含 16-bit & 24-bit）
│   ├── app_benchmark.py         # 下游验证（1024 点 DDS/FFT SFDR + Softmax/Tanh 误差）
│   ├── gen_vectors.py           # 生成供 Verilog TB 使用的 hex 测试向量
│   └── plot_figures.py          # 生成 300-DPI IEEE 双栏标准图表（PDF + PNG）
├── rtl/
│   ├── sf_uhcordic_core.v       # 本文核心微架构（纯 Verilog-2001，0 DSP48 / 0 BRAM）
│   ├── sf_uhcordic_array.v      # 多通道并行封装（LANES 参数化）
│   ├── range_reduction.v        # 圆周全象限与双曲范围规约（CSD 无乘法实现）
│   ├── baseline_std_cordic.v    # 基线1：传统统一圆周/双曲 16 级流水线 CORDIC（含重复迭代与缩放补偿）
│   ├── baseline_pwl_lut.v       # 基线2：同精度、同双模式的常规分段线性近似（PWL）架构
│   └── fpga_board_top.v         # 真机上板顶层（片上激励 ROM + Vivado ILA 抓波核）
├── tb/
│   └── tb_sf_uhcordic.v         # 自检 Testbench（逐拍比特精确比对 + 导出 SAIF 翻转率）
├── scripts/
│   ├── run_sim.ps1              # 一键运行 Vivado 2020.2 xsim 仿真并可选生成 .saif
│   ├── vivado_impl.tcl          # Non-Project OOC/Top 综合、布局布线、时序与 SAIF 功耗报告
│   ├── sweep_fmax.py            # 粗估 + 有限步二分法寻找 Post-Route WNS >= 0 的极限 fmax
│   └── parse_reports.py         # 解析 .rpt 生成 Markdown 与 LaTeX 论文表格
├── results/
│   ├── sim_logs/                # 仿真日志、参数寻优 CSV、误差统计 CSV、SAIF 文件
│   ├── vivado_rpt/              # 两块板卡各配置的原始 Post-Route .rpt 文件
│   ├── tables/                  # 自动生成的 Markdown & LaTeX 表格
│   └── figures/                 # 出版级图表（PDF + PNG）
└── paper/
    ├── sota_literature.csv      # 近三年（2023–2026）对标文献数据表（含标准化字段）
    ├── outline_ieee_esl.md      # IEEE ESL 四页短文详细大纲与篇幅预算
    └── manuscript_esl.tex       # 自动嵌入实测表格与图表引用的 IEEEtran LaTeX 成稿骨架
```

---

## 4. 建议推进路线与质量验收标准（结果导向）

> **核心纪律**：所有论文数值必须由脚本直接解析仿真日志与 Vivado 原始 `.rpt` 生成，严禁编造任何误差、资源、主频或功耗数据。以下 6 个阶段为建议推进顺序，Agent 可按需交叉并行或小步迭代，每完成关键里程碑后更新 `PROGRESS.md` 并执行 `git commit`。

### 阶段 1：环境探测、数学建模与帕累托寻优
1. 初始化项目目录与 Git 仓库；探测本机 Vivado 2020.2、Python 与 `AX7020_docs` 路径写入 `config.yaml`。
2. 实现 `golden_model.py`（双精度参考 + 纯整数位运算复现补码算术右移与截断的比特精确模型）。
3. 运行 `param_sweep.py`，对比**方案 A（Radix-4 Booth/SD）**与**方案 B（Radix-2 + 线性尾项）**在 $M \in \{4,5,6\}$、$K \in \{2,3,4,5\}$、$G \in \{2,3,4\}$ 以及规约域偏置补偿下的 MaxAE、MAE、RMSE、SQNR（dB），并确定 16-bit 主配置与 24-bit 消融配置。
4. 运行 `app_benchmark.py`：
   - **DSP 场景（1024 点 DDS/FFT）**：选取与 1024 互质的奇数频点（如 bin 17 / 23）避免谐波折叠，测算 SFDR（dBc）与 SQNR。
   - **边缘 AI 场景（Softmax / Tanh）**：Softmax 采用数值稳定形式 $\exp(x_i - x_{\max})$（明确 $x < -4$ 时的下溢置零策略），归一化除法使用双精度浮点参考以隔离评估超越函数前端精度，统计最大概率误差与 KL 散度。
5. 生成 10,000+ 组随机输入与边界极值（$0, \pm\pi/4, \pm\pi/2, \pm\pi, \pm 4$）测试向量。
6. **质量基准**：16-bit 模式下圆周与双曲有效 SQNR 均达到 $\ge 70\text{ dB}$（目标 $>75\text{ dB}$），且微旋转级数 $K \le 4$、$M \le 6$。

### 阶段 2：参数化 Verilog RTL 与公平基线实现
1. 编写可综合 Verilog-2001 模块 `range_reduction.v`、`sf_uhcordic_core.v`、`sf_uhcordic_array.v`：
   - 显式声明 `(* use_dsp = "no" *)` 与 `(* rom_style = "distributed" *)`，严禁非常量 `*` / `/`；所有有符号右移均使用 `signed` 与 `>>>`。
   - 明确并记录端到端流水线总延迟 `Latency_Cycles`（含范围规约与输出重构）。
2. 在同等位宽、同支持圆周+双曲双模式、相近精度（~70 dB SQNR）下实现两个公平基线：
   - `baseline_std_cordic.v`：传统 16 级流水线统一 CORDIC（含 $i=4,13$ 重复迭代、同口径范围规约与缩放因子补偿）。
   - `baseline_pwl_lut.v`：同精度分段线性近似架构（明确分段数与常规乘法器实现方式，允许综合器按常规方式推断 DSP48 以体现本文零 DSP 优势）。
3. **质量基准**：通过 Vivado `xvlog` / `synth_design` 语法与 Lint 检查，无锁存器推断与位宽符号告警。

### 阶段 3：比特精确仿真与 SAIF 翻转率导出
1. 编写 `tb_sf_uhcordic.v`，覆盖圆周模式、双曲模式及**每拍随机翻转 `mode` 的背靠背无气泡压力测试**。
2. 通过 `run_sim.ps1` 调用 Vivado 2020.2 `xsim` 运行仿真，同时为同芯片横向对比组导出仿真翻转率文件 `.saif`。
3. **质量基准**：`sf_uhcordic_core` 与 Python 纯整数模型实现 **0 mismatch（100% 比特精确一致）**；两个基线模块同步完成仿真并输出误差对比 CSV。

### 阶段 4：Vivado 2020.2 自动化实现、OOC 评测与 SAIF 功耗分析
1. 编写 Non-Project Batch 脚本 `vivado_impl.tcl`，完整执行 `synth_design -> opt_design -> place_design -> route_design`，导出 Utilization、Timing Summary 和 Power 报告。
2. **统一评估口径**：横向对比组与双板可扩展性组**统一采用 OOC 模式（`synth_design -mode out_of_context`，外包输入/输出寄存器边界）**，保证所有 $f_{\max}$、面积与功耗横向可比；单通道横向对比组通过 `read_saif` 反标真实翻转率执行 `report_power`。
3. 运行 `sweep_fmax.py`（采用“单次综合估算初值 + 最多 6 轮布局布线二分精搜，周期步长 $\le 0.1\text{ ns}$”控制总运行耗时），锁定 Post-Route WNS $\ge 0\text{ ns}$ 的真实极限主频 $f_{\max}$：
   - **同芯片横向对比组（`xc7z020`）**：`SF-UHCORDIC (16-bit, 1-lane)`、`SF-UHCORDIC (24-bit, 1-lane)`、`baseline_std_cordic`、`baseline_pwl_lut`。
   - **双板可扩展性组（`xc7z020` vs. `xc7k325t`）**：`SF-UHCORDIC (16-bit)` 在 `LANES = 1, 2, 4, 8` 下的 LUT、FF、$f_{\max}$、总吞吐率（GSPS）与动态功耗（mW）。
4. 运行 `parse_reports.py` 自动计算 $\text{ADP} = \text{LUT} \times T_{\text{clk}}$、$\text{ADP}_{\text{lat}} = \text{LUT} \times \text{Latency (ns)}$、$\text{PDP} = \text{Power} \times T_{\text{clk}}$、能效（pJ/op）、吞吐密度（MSPS/kLUT），导出 Markdown 与 LaTeX 表格。
5. **质量基准**：全部配置均为 Post-Route 实测且 WNS $\ge 0$；本文核心严格满足 DSP48E1 = 0、BRAM = 0。

### 阶段 5：出版级图表绘制与真机上板顶层生成
1. 由主 Agent 编写并运行 `plot_figures.py`，严格适配 IEEE 双栏宽度（单栏 3.5 inch / 跨栏 7.16 inch）、300 DPI、8–9 pt 清晰字号、色盲友好配色，生成直接服务于 4 页 ESL 论文的精简图表集（**消除原版图号冲突与超页风险**）：
   - **`fig2_accuracy_and_apps.pdf`**（跨栏复合图）：(a) 圆周/双曲绝对误差分布与偏置舍入消融；(b) 1024 点 DDS/FFT 频谱图（标注 SFDR）与 Softmax 误差分布；
   - **`fig3_dual_fpga_scalability.pdf`**（单栏或跨栏双子图）：`xc7z020` 与 `xc7k325t` 在 1/2/4/8 通道下的吞吐率（GSPS）、动态功耗与能效可扩展性曲线；
   - （注：**`Fig. 1`** 专留给论文架构框图，可使用 TikZ 或矢量绘图生成；基线对比数据直接汇总于跨栏 **Table I**，必要时另存辅助柱状图 `aux_baseline_comparison.pdf` 备用）。
2. 参考 `AX7020_docs` 编写 `rtl/fpga_board_top.v` 与 `constraints/ax7020_top.xdc`（片上激励 ROM + Vivado ILA 抓波核），完成完整带 I/O 的 bitstream 综合实现验证，并提供简洁的上板抓波说明。

### 阶段 6：IEEE ESL 四页论文骨架与文献对比表装配
1. 创建 `paper/sota_literature.csv`（预填本文实测行 + 两个本地复现基线行，预留 5 行近三年 SOTA 文献槽位标记 `[TODO_SOTA]`，绝不编造外部文献数据），并支持 `parse_reports.py` 一键刷新 LaTeX 主对比表。
2. 由主 Agent 撰写 `paper/outline_ieee_esl.md` 与结构完整、可直接编译的 `paper/manuscript_esl.tex`（`IEEEtran` 模板），自动 `\input` 实测表格并绑定 `results/figures/` 下的图表。

---

## 5. 合规与防错红线

* **严禁数据造假**：若某配置时序未收敛或外部文献未检索，必须如实记录或保留 `[TODO_SOTA]`，严禁估算或捏造 LUT / 主频 / 功耗 / SOTA 数值。
* **定点对齐规范**：Verilog 有符号数必须显式声明 `signed` 并使用 `>>>` 算术右移；Python 定点模型严禁混入浮点运算或 `math.floor`，确保 100% 比特精确。
* **评估口径透明**：所有 OOC 布局布线结果与 SAIF / 无矢量功耗估算方式必须在 `PROGRESS.md` 和论文表格脚注中如实标注。

---

## 6. 配套材料一：近三年对比文献检索式与对比表字段规范

用于检索 **2023–2026** 年发表的 4–6 篇对标论文并填入 `paper/sota_literature.csv`：

### 6.1 推荐检索式（IEEE Xplore / Web of Science / Google Scholar）
* **检索式 A（免缩放/混合 CORDIC 主战场）**：
  ```text
  ("Scaling-Free CORDIC" OR "Hybrid CORDIC" OR "Unified CORDIC") AND ("FPGA" OR "VLSI") AND ("low-latency" OR "multiplierless" OR "hyperbolic")
  ```
* **检索式 B（统一三角/双曲超越函数硬件加速）**：
  ```text
  ("transcendental functions" OR "hyperbolic" OR "trigonometric") AND ("CORDIC" OR "piecewise linear") AND "FPGA" AND ("LUT" OR "DSP")
  ```
* **检索式 C（面向 AI Softmax/激活函数的双曲 CORDIC 热点交叉）**：
  ```text
  ("Softmax" OR "activation function" OR "exponential") AND "CORDIC" AND "FPGA" AND ("low-complexity" OR "hardware architecture")
  ```

### 6.2 `paper/sota_literature.csv` 强制字段（缺失项填 `N/A`）

| CSV 字段名 | 含义与单位 | 摘录与归一化要点 |
| :--- | :--- | :--- |
| `Paper_Ref` | 作者与年份，如 `[1] Zhang et al. (TCAS-II, 2024)` | 优先选 TCAS-II、TVLSI、IEEE ESL、JRTIP、Electronics 近三年文章 |
| `Modes_Supported` | 支持模式（`Circ` / `Hyp` / `Unified`） | 突出本文支持统一圆周+双曲双模式 |
| `FPGA_Device` | 器件型号（如 `xc7z020` / `xc7k325t` / `Artix-7`） | 优先找 Xilinx 7-Series（28nm）同代芯片文章 |
| `Bit_Width` | 输出位宽（bits，如 `16` / `24`） | 与本文对应位宽分组对比 |
| `LUTs` / `FFs` / `DSP48` / `BRAM` | 布局布线后硬件资源 | 重点凸显本文 `DSP48=0, BRAM=0` 优势 |
| `Latency_Cycles` | 端到端流水线延迟（Clock Cycles） | 注明是否含前端范围规约 |
| `Fmax_MHz` | 最高工作频率（MHz） | 必须记录布局布线后（Post-Route）主频 |
| `Power_mW` | 动态/总功耗（mW） | 注明测试频率与是否 SAIF 反标，便于计算 pJ/op |
| `Accuracy_Metric` | MaxAE / MAE / SQNR (dB) | 统一换算为 LSB 或 dB 便于横向对齐 |
| `ADP_LUT_ns` | $\text{LUTs} \times (1000 / f_{\max})$ | 脚本自动计算 |
| `Throughput_Density` | $\text{MSPS} / \text{kLUT}$ | 脚本自动计算 |

---

## 7. 配套材料二：面向 *IEEE Embedded Systems Letters* (ESL) 四页短文篇幅预算

严格控制在 **4 页双栏（IEEEtran）**内，采用 **3 图 + 1 跨栏表**布局避免超页：

| 章节 | 建议篇幅 | 核心内容与必须包含的元素 |
| :--- | :--- | :--- |
| **Title, Abstract & Index Terms** | 0.35 页 | 标题突出 *Scaling-Free, Unified, Low-Latency, Multiplierless, FPGA*；摘要用实测硬数据收尾（延迟缩减比例、0 DSP/BRAM、双板吞吐率与 ADP/能效提升）。 |
| **I. Introduction** | 0.55 页 | 切入痛点：DSP（DDS/FFT）与边缘 AI（Softmax/Tanh）均高频调用三角与双曲函数，传统 CORDIC 延迟高/双曲收敛域窄/吃 DSP，PWL 受限于大表或乘法器。3 条 bullet 明确本文贡献。 |
| **II. Mathematical Formulation of SF-UHCORDIC** | 0.85 页 | 1) CSD 范围规约与块浮点双曲重构公式；<br>2) 粗 LUT + 高基/混合二阶免缩放微旋转与三阶/四阶泰勒误差界推导（说明为何免 Z 通路与免缩放）；<br>3) 规约域误差偏置感知舍入模型。 |
| **III. Low-Complexity Hardware Microarchitecture** | 0.75 页 | 1) **Fig. 1（微架构框图）**：前端 CSD 规约、分布式粗 LUT、统一移位加减微旋转流水级、后处理重构；<br>2) 关键路径切分、`LANES` 并行阵列与强制 0 DSP48 / 0 BRAM 设计策略。 |
| **IV. Experimental Results & Comparative Analysis** | 1.15 页 | 1) **精度与下游应用**：引用 **Fig. 2**（`fig2_accuracy_and_apps.pdf`，精度消融 + DDS SFDR + Softmax 误差）；<br>2) **同芯片横向对比（Table I，跨栏）**：本文（16/24-bit）vs. 本地双基线 vs. 近三年 SOTA（Post-Route + SAIF 功耗）；<br>3) **双板可扩展性与真机验证**：引用 **Fig. 3**（`fig3_dual_fpga_scalability.pdf`，`xc7z020` vs. `xc7k325t`）并汇报 AX7020 ILA 真机实测一致性。 |
| **V. Conclusion & References** | 0.35 页 | 4–5 句精炼总结；参考文献精选 12–15 篇。 |

---

## 附录 A：关键自检红线（供开发与复核参考）

| 维度 | 核心红线检查项 |
| :--- | :--- |
| **算法与定点** | Python 定点模型 100% 纯整数位运算（无浮点/`math.floor`）；16-bit 圆周/双曲全域有效 SQNR $\ge 70\text{ dB}$；24-bit 消融参数匹配 24-bit 有效精度；覆盖 $0, \pm\pi, \pm 4$ 边界点。 |
| **RTL 编码** | `sf_uhcordic_core.v` 与 `range_reduction.v` 无非常量 `*`/`/`，显式包含 `(* use_dsp = "no" *)` 与 `(* rom_style = "distributed" *)`，有符号右移均用 `signed` + `>>>`。 |
| **比特精确仿真** | `xsim` 仿真日志严格 **0 mismatch**，覆盖每拍随机翻转 `mode` 的背靠背输入，并成功导出 `.saif`。 |
| **Vivado 实现** | 全部结果来自 Vivado 2020.2 完整 Post-Route 报告且 WNS $\ge 0\text{ ns}$；本文核心 DSP48E1 = 0、BRAM = 0；横向对比与可扩展性统一 OOC 口径。 |
| **图表与论文** | 严格 3 图 + 1 跨栏表适配 4 页 ESL，图号无冲突、无图例遮挡；LaTeX 数值与 `.rpt` 逐位一致；未检索外部文献仅保留 `[TODO_SOTA]`。 |
