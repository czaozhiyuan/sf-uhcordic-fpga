# SF-UHCORDIC 第三轮最终验收报告

**审核版本：** `5502ec30bf65b0b17bf566b952995a83601e8ad6`  
**对照版本：** R1 `45f1061`，R2 `3e7b857`  
**目标期刊：** IEEE Embedded Systems Letters（ESL）

| 核心问题 | 第三轮结论 |
|---|---|
| 整体工作量是否达到 ESL 投稿预期 | **达到，且实验工作量比较充分** |
| 核心 FPGA 架构是否具有发表价值 | **具有** |
| R2 的阈值错误是否彻底修复 | **已修复** |
| 新版 AX7020 板测是否有效 | **有效，独立复算 0 mismatch** |
| 六配置实现报告是否完全对应最新 RTL | **没有，发现版本归属问题** |
| 当前模拟审稿结论 | **Minor Revision（小修）** |
| 综合评分 | **85.5 / 100** |
| 投稿就绪度 | **88%** |
| 是否建议今天直接投稿 | **暂不建议，完成最后一轮针对性整改后投稿** |

我的判断是，**这个项目已经具备一篇 IEEE ESL 论文所需要的核心技术内容。没有必要继续增加算法功能、提高位宽或者追求更高 Fmax。**

但是，本轮发现的遗留问题仍然超过单纯的 Overleaf 编译检查。其中有两项会直接影响审稿人对实验严谨性的判断。

---

# 一、三轮审稿评分对比

满分按每项 10 分计算，沿用第二轮评价维度。

| 评价维度 | R1 | R2 | R3 | 本轮评价 |
|---|---:|---:|---:|---|
| 创新性 | 5 | 6.5 | **7.5** | 面向专用资源受限 FPGA 的架构组合具有明确价值 |
| 数学严谨性 | 4 | 6 | **8.5** | 双曲阈值问题解决，圆周边界仍有微小表述问题 |
| RTL 实现质量 | 8 | 8.5 | **9.5** | 流水线、资源利用和范围约简实现优秀 |
| 功能验证 | 8 | 8 | **9.5** | 全域验证与新版边界 ILA 显著增强可信度 |
| 实验公平性 | 4 | 8 | **8.5** | 基线精度口径统一，部分实现报告仍为旧版 |
| 性能竞争力 | 6 | 8.5 | **9** | 764 LUT、161.1 MHz、8 周期具有竞争力 |
| SOTA 对比 | 2 | 5 | **7** | 两表拆分合理，部分架构标签仍需修订 |
| 嵌入式应用价值 | 6 | 7 | **8** | DDS 和实际 FPGA 验证足以支撑短论文 |
| 论文完成度 | 4 | 6 | **8.5** | 主线完整，仍需修正事实性描述和确认版面 |
| 可复现性 | 7 | 7 | **9** | 原始报告已经归档，仍有复现链缺口 |
| **合计** | **54** | **70.5** | **85.5** | **较第二轮提高 15 分** |

| 成熟度 | R1 | R2 | R3 |
|---|---:|---:|---:|
| 工程实现成熟度 | 85% | 91% | **97%** |
| 实验论证成熟度 | 60% | 84% | **91%** |
| 论文论证成熟度 | 40% | 68% | **82%** |
| 综合投稿就绪度 | 55% | 78% | **88%** |
| 审稿结论 | Reject | Major Revision | **Minor Revision** |

投稿就绪度是对现有证据和剩余整改成本的综合判断，不代表录用概率。

本轮确认了本地 HEAD 与本地 `origin/master` 引用一致，受 Git 跟踪的文件没有工作区修改。没有重新访问远程 GitHub 确认服务器最新状态。

---

# 二、R2 第一项验收：阈值统一与全域穷举

## 2.1 RTL 与 Python 阈值完全一致

核查文件：

- [range_reduction.v](rtl/range_reduction.v#L66)
- [golden_model.py](sim_py/golden_model.py#L92)
- [gen_exhaustive_rtl_vectors.py](sim_py/gen_exhaustive_rtl_vectors.py)
- [tb_exhaustive_rtl.v](tb/tb_exhaustive_rtl.v)
- [xsim_exhaustive_91271.log](results/sim_logs/xsim_exhaustive_91271.log)

采用的阈值公式为

\[
T_i=\left\lceil(i+0.5)\ln(2)\times4096\right\rceil,
\quad i=0,\ldots,11
\]

我直接从 RTL 提取常量，与 Python 运行时生成的阈值和独立数学计算结果对照。

| 阈值 | R2 RTL | R3 RTL | Python / 理论值 | 验收 |
|---|---:|---:|---:|---|
| TH_0 | 1420 | 1420 | 1420 | ✓ |
| TH_1 | 4259 | 4259 | 4259 | ✓ |
| TH_2 | 7098 | 7098 | 7098 | ✓ |
| TH_3 | 9937 | 9937 | 9937 | ✓ |
| TH_4 | 12776 | 12777 | 12777 | ✓ |
| TH_5 | 15615 | 15616 | 15616 | ✓ |
| TH_6 | 18454 | 18455 | 18455 | ✓ |
| TH_7 | 21293 | 21294 | 21294 | ✓ |
| TH_8 | 24132 | 24133 | 24133 | ✓ |
| TH_9 | 26971 | 26972 | 26972 | ✓ |
| TH_10 | 29810 | 29811 | 29811 | ✓ |
| TH_11 | 32649 | 32651 | 32651 | ✓ |

**12/12 全部正确。**

尤其是 `TH_11=32651`，本轮正确处理了上一轮单纯采用四舍五入仍然不能保证严格最近整数选择的问题。

24 位分支的 12 个阈值也与对应的 `ceil` 公式一致。本轮未对 24 位输入进行全域 RTL 穷举。

## 2.2 全部 65,536 个双曲输入码独立复算

我按照 RTL 的无符号绝对值比较、温度计编码、指数符号恢复以及 Q17 常量表重新遍历所有输入码。

| 检查项目 | 独立复算结果 | 验收 |
|---|---:|---|
| 双曲输入范围 | −32768～32767 | ✓ |
| 输入码数量 | 65,536 | ✓ |
| 非最近整数指数 | **0** | ✓ |
| 真实数学残差越界 | **0** | ✓ |
| Q17 残差超出允许量化界限 | **0** | ✓ |
| 最大真实残差绝对值 | 0.346572420091 | ✓ |
| 最大 Q17 残差绝对值 | 0.346572875977 | ✓ |
| 理论 \(\ln 2/2\) | 0.346573590280 | ✓ |

因此，对于当前 16 位 Config E/F，以下核心数学主张成立。

\[
k=\operatorname{round}\left(\frac{x}{\ln2}\right)
\]

\[
|x-k\ln2|\leq\frac{\ln2}{2}
\]

**第二轮最严重的技术缺陷已经关闭。**

另外有一个值得修订的验证细节。[exhaustive_eval.py](sim_py/exhaustive_eval.py) 中原有的越界判断使用了半个输入 LSB 的容差，比论文给出的 Q17 容差宽松。本轮采用更严格的论文界限复算，结果依然为零，因此不影响核心结论。

## 2.3 全部 91,271 条向量的独立检查

我读取了本地完整的 `vectors_exhaustive_91271.hex`，重新调用当前黄金模型计算所有输入，并逐条比较 \(x,y,k\)。

| 检查项目 | 结果 |
|---|---:|
| 圆周合法输入码 | 25,735 |
| 双曲合法输入码 | 65,536 |
| 合计 | **91,271** |
| 输入顺序或覆盖异常 | **0** |
| 向量与当前黄金模型失配 | **0** |

归档 xsim 日志记录如下。

| 配置 | RTL 输出数量 | xsim 失配 |
|---|---:|---:|
| A：Pre-scaled CORDIC | 91,271 | 仅采集输出 |
| B/C：PWL-64 | 91,271 | 仅采集输出 |
| D：CSD | 未实例化 | 未验证 |
| E：Threshold | 91,271 | **0** |
| F：Pipe-Threshold | 91,271 | **0** |

我检查了测试台，E/F 使用的是 `!==` 比较，覆盖了 X/Z 异常值，并且同时检查输出计数。因此，这份日志具有实质验证价值。

需要严格区分两件事：

- **归档 xsim 证明 E/F 各完成 91,271 条 RTL 零失配验证。**
- 本轮独立验证了向量、黄金模型、阈值及日志对应的检查逻辑。重新启动 xsim 的审批请求发生工具初始化失败，未能完成第二次独立 RTL 仿真。这不是用户拒绝授权。

## 2.4 精度数据独立复算

我直接读取了本地 A、B/C 的穷举 RTL 输出 CSV，同时对 E 的完整黄金向量重新统计。

| 架构 | Circular SQNR | Circular MaxAE | Exp SQNR，\([-4,4]\) |
|---|---:|---:|---:|
| A：Pre-scaled CORDIC | 88.2874 dB | 1.51088 LSB | 88.2609 dB |
| B/C：PWL-64 | 89.5011 dB | 1.03438 LSB | 89.1977 dB |
| D：CSD，模型复算 | 91.4110 dB | 0.95375 LSB | 86.3640 dB |
| **E/F：Threshold** | **91.4110 dB** | **0.95375 LSB** | **86.3735 dB** |

E/F 的最大指数重构相对误差为 **0.0143535%**，与论文的 0.0144% 一致。

圆周误差小于 1 LSB 这一项现在可以放心写入摘要和结论。

双曲精度确实弱于 A 和 B/C，正文已经主动说明了这一代价，这种写法是正确的。

### 一处极小的数学表述问题

论文第 44～46 行将圆周约简结果严格限定在 \([-\pi/4,\pi/4]\)。

独立检查发现，输入码 `-3217` 时：

\[
|\hat r|=0.785400390625
\]

而

\[
\pi/4=0.785398163397
\]

两者相差约 \(2.23\times10^{-6}\) rad。

这是常量量化和负边界比较规则造成的单码差异，不影响已复算的 0.954 LSB 精度。

建议在论文中给圆周内部残差增加量化容差，无需修改现有 RTL。

**第一项验收结论：核心数学与 E/F 验证通过，六配置完整验证仍有 D 的证据缺口。**

---

# 三、R2 第二项验收：AX7020 Config E 实板验证

## 3.1 当前确实是新版 Config E

[fpga_board_top.v](rtl/fpga_board_top.v) 中明确实例化了：

```verilog
sf_uhcordic_core #(
    .DATA_WIDTH (16),
    .RR_MODE    (1)
) u_sf_core (
```

同时，板级 timing report 的 `sys_clk` 周期为 20 ns，对应 50 MHz。

当前本地 bitstream 的 SHA256 经实际重新计算为：

```text
0B54F5BCBB9136A514FF2EC89692D5DE69A346880AEC97AFC9A829F24DFF1E34
```

与 [ax7020_hw_verify.txt](results/sim_logs/ax7020_hw_verify.txt) 和 README 完全一致。

这一点较第二轮有明显进步。

## 3.2 独立解码 ILA 原始 CSV

我没有直接采用验证脚本给出的 PASS 字符串，而是读取 [ax7020_ila_capture.csv](results/sim_logs/ax7020_ila_capture.csv)，重新拼接被 Vivado 拆分的探针位段，恢复有符号输入、输出与指数。

分别尝试 7、8、9 拍延迟重新比较。

| 假定流水线延迟 | 失配数 |
|---|---:|
| 7 cycles | 1,015 |
| **8 cycles** | **0** |
| 9 cycles | 1,013 |

这一结果明确支持当前 8 拍流水线对齐关系。

| 采样统计 | 独立复算 |
|---|---:|
| 原始采样 | 1,024 |
| 有效对齐采样 | 1,016 |
| Circular | 464 |
| Hyperbolic | 552 |
| 模式翻转次数 | 96 |
| 最长连续逐拍模式交替 | 33 拍 |
| 硬件输出失配 | **0** |

**板测数据的有效性通过验收。**

这里的验收基于归档原始采样和本地 bitstream 哈希。本轮未重新连接 JTAG、重新烧录或重新采集。

## 3.3 边界覆盖是否真实

| 验证内容 | 实际覆盖 | 结论 |
|---|---:|---|
| 12 个正向阈值的相邻码 | 24/24 | ✓ |
| 12 个负向阈值的相邻码 | 24/24 | ✓ |
| R2 明确列出的 8 个错误码 | 8/8 | ✓ |
| 双曲最小码 −32768 | 是 | ✓ |
| 双曲最大码 32767 | 是 | ✓ |
| 圆周合法域两端 ±12867 | 是 | ✓ |
| 连续模式翻转 | 是 | ✓ |
| 圆周四个象限切换点的双侧相邻码 | 不完整 | △ |

这次 ILA 已经具备识别新旧阈值实现的能力。

尤其是 `±24132`、`±26971`、`±29810`、`±32649`，均实际出现在有效采样中。

## 3.4 本轮新发现：圆周扫描范围存在偏差

当前板级代码的圆周扫描包含：

```verilog
wire signed [8:0] circ_idx =
    $signed({1'b0, seq_cnt[7:0]}) - 9'sd104;
```

以及：

```verilog
stim_theta =
    (circ_idx <<< 6) +
    (circ_idx <<< 5) +
    (circ_idx <<< 4);
```

独立解码得到的圆周输入实际范围为：

| 项目 | 数值 |
|---|---:|
| 最小输入码 | −12867 |
| 最大输入码 | **16912** |
| 最大实际角度 | **4.12890625 rad** |
| 超出论文圆周输入域的样本 | **74 条** |
| 域内圆周样本 | 390 条 |

另外，圆周四个实际切换位置缺少对应的另一侧相邻输入码：

```text
-9650、-3218、3216、9650
```

这不会推翻 1,016 条硬件零失配结果，但报告中把全部圆周样本描述为 `[-pi,+pi] sweep` 不准确。

同样，报告中的双曲 `[-4,+4] sweep` 也与实际采样不符，实际覆盖了完整输入域两端。

建议直接准确描述现有实测集合。如果希望彻底消除这一问题，再调整板级激励并重新采集一次即可。

**第二项验收结论：通过，附带采样范围描述修正。**

---

# 四、R2 第三项验收：六配置 Vivado 原始报告

## 4.1 原始报告已经完整纳入 Git

当前 `results/vivado_rpt/matrix_v2/` 下共计 **36 份 Git 跟踪的原始报告**。

对应：

\[
6\text{ configurations}
\times2\text{ clock targets}
\times3\text{ report types}=36
\]

板级另外归档了 timing、utilization、power 三份报告。

这是第三轮非常有价值的一次改进，第二轮原始报告完全未纳入版本控制的问题已经解决。

## 4.2 六配置数据逐项复核

以下数据直接来自归档 Vivado 报告。

| Config | LUT | FF | DSP/BRAM | MHz | WNS/ns | WHS/ns | 100 MHz 动态功耗 |
|---|---:|---:|---:|---:|---:|---:|---:|
| A | 1924 | 1115 | 0/0 | 165.016 | +0.293 | +0.100 | 51 mW |
| B | 462 | 179 | 2/1 | 109.963 | +0.183 | +0.179 | 15 mW |
| C | 944 | 269 | 0/0 | 107.643 | +0.184 | +0.145 | 26 mW |
| D | 772 | 336 | 0/0 | 109.337 | +0.069 | +0.157 | 25 mW |
| **E** | **764** | **334** | **0/0** | **161.108** | **+0.353** | **+0.161** | **23 mW** |
| F | 736 | 363 | 0/0 | 161.005 | +0.260 | +0.171 | 25 mW |

与 [comparison_table.tex](results/tables/comparison_table.tex)、[matrix_v2_summary.csv](results/tables/matrix_v2_summary.csv) 对照，主要资源、频率、时序裕量和动态功耗数字一致。

六配置均满足归档报告中的 setup 和 hold 要求。

## 4.3 Config E 的主要性能收益成立

以报告中的实际时钟周期计算。

| 指标 | E 相对 A | E 相对 C |
|---|---:|---:|
| LUT | **减少 60.3%** | **减少 19.1%** |
| FF | 减少 70.0% | 增加 24.2% |
| 工作频率 | 降低 2.4% | **提高 49.7%** |
| 核心延迟 | 缩短至约 1/2.56 | 增加约 6.9% |
| ADP_clk | **减少 59.3%** | **减少 45.9%** |
| ADP_lat | **改善 6.45 倍** | **减少 13.5%** |
| 100 MHz 动态功耗估算 | 减少 54.9% | 减少 11.5% |

当前摘要中的主要百分比可以从归档数字复算。

论文对 PWL 的比较已经比较克制，特别是保留了 B 在允许使用专用资源时更小的事实，也说明了 C 的 FF 优势。

## 4.4 关键遗留问题一：报告版本没有完全同步

这是本轮最需要重视的发现。

我检查了 timing report 内部的生成日期。

| 配置 | Fmax 报告日期 | 是否使用修改过的阈值前端 |
|---|---|---|
| A | 2026-12-22 | 是 |
| B | 2026-12-22 | 是 |
| C | 2026-12-22 | 是 |
| D | 2026-12-22 | 否，CSD |
| **E** | **2026-12-26** | **是，新版** |
| F | 2026-12-22 | 是 |

阈值修复提交为 12 月 26 日的 `7ec1b37`。

继续追踪 RTL 可以确认：

- A 显式使用 `RR_MODE=1`。
- B/C 使用 `range_reduction` 的默认参数，即 `RR_MODE=1`。
- F 使用 `RR_MODE=2`，共享修复后的阈值常量。
- D 使用独立 CSD 路径。

因此，**A、B、C、F 的归档实现结果不能直接作为最新 ceil 阈值版本的完整实现证据。**

这不是凭空担忧。E 自身的重新实现已经表现出变化。

| Config E | R2 | R3 |
|---|---:|---:|
| LUT | 768 | 764 |
| FF | 336 | 334 |
| WNS | +0.332 ns | +0.353 ns |
| WHS | +0.147 ns | +0.161 ns |
| 动态功耗 | 24 mW | 23 mW |

即使阈值只改变了少量常量，也可能影响综合优化、LUT 映射及布局布线。

**建议重新实现 A、B、C、F，更新对应报告和表格。** D 走独立前端，可保留现有报告并说明版本。

这是目前唯一值得优先投入较多机器运行时间的工作。

## 4.5 关键遗留问题二：论文中的关键路径解释与报告冲突

[manuscript_esl.tex](paper/manuscript_esl.tex) 中写道：

> confirming Config E already shifts the critical path out of the frontend.

但是新版 [Config E timing report](results/vivado_rpt/matrix_v2/mat_E_sf_thresh_8c_fmax_timing.rpt) 最差 setup 路径为：

```text
Source:
th_reg_reg[0]/C

Destination:
gen_arch_e.u_core/u_range_red/
gen_rr_thresh_2stg.exp_k_s0a_reg[1]/D
```

该路径仍然位于范围约简前端。

同时，原始报告给出的逻辑级数为：

| 配置 | 最差路径逻辑级数 | CARRY4 |
|---|---:|---:|
| D | **17** | 10 |
| E | **7** | 1 |
| F | 10 | 5 |

正文写的是 D 有 18 级逻辑，实际最差路径为 17 级。

建议将相关段落改为：

> The comparator-based frontend reduces the worst-case logic depth from 17 to 7 levels and the number of CARRY4 primitives from 10 to 1. Config E achieves 161.1 MHz, while an additional frontend pipeline stage provides no measurable frequency improvement under the evaluated implementation flow.

这一修改保留了实验能够证明的架构贡献。

---

# 五、SOTA 对比与创新性评价

## 5.1 两张表分开是正确的

当前：

- [Table I](results/tables/comparison_table.tex) 只比较六种本地实现。
- [Table II](results/tables/sota_arch_table.tex) 比较已有工作的架构特征。

这种结构明显优于第二轮。

外部论文的功耗、器件、工艺和本地统一测试条件不再混列，避免了最容易受到质疑的跨平台性能比较。

## 5.2 外部文献仍有一处明确的分类问题

我重新查询了部分原始论文。

| 文献 | 本轮复核 |
|---|---|
| Aggarwal 2016 | 当前仓库缺少足以独立确认零 DSP 的定量材料 |
| Tang 2020 | 300 LUT、98 FF、5 DSP、3 周期可确认 |
| Qin 2022 | Kintex-7 325T、28 mW、100 MHz 下 60 ns 可确认 |
| Verma 2023 | 架构比较具有相关性，零 DSP 等细项本轮未完全核实 |
| Paramasivam 2025 | 具有相关性，但需区分 FFT 系统与独立 CORDIC 单元 |

最明显的问题是 Tang 2020 被标注为 `Scale-Free = Yes`。

其原文明确讨论了缩放因子 \(K\) 的近似和输入变量预补偿。这与本文采用局部 Taylor 旋转消除传统尺度补偿的定义存在区别。

建议改为 `Pre-scaled` 或 `No (pre-comp.)`。

原始文献可查阅 [Tang and Xu, Electronics 2020](https://www.mdpi.com/2079-9292/9/9/1521)。

Qin 的论文 Table 6 给出的是 5 次迭代，Table 7 给出 100 MHz 下首次计算为 60 ns。因此当前写成 6 cycles 有依据，但应明确这是首次结果延迟。其原文还报告了 1,438 LUTs + FF 的合计指标，不能直接当作 1,438 LUT 使用。[Qin et al., Sensors 2022](https://www.mdpi.com/1424-8220/22/19/7489)

对于无法确认的架构特征，直接填写 `--` 或 `NR`，比填写未经证实的 `Yes` 更稳妥。

## 5.3 对创新性的最终判断

我认为这篇文章真正能够支撑发表的贡献有三项。

1. **将双模式粗旋转映射到 FPGA LUT6 原生结构。** 六位地址直接结合模式位与角度高位，使双模式支持具有较低的附加代价。
2. **将 Radix-4 残差重编码、静态二阶项裁剪与流水线舍入联合设计。** 最终实现了 8 拍、零 DSP、零 BRAM，同时保持全圆周域小于 1 LSB。
3. **使用有限输入域的精确阈值比较改善范围约简。** 与 CSD 配置的消融对照给出了明确硬件收益。

这些方法中的单独组成部分已有相关研究基础，因此我不会给创新性 9 分或 10 分。

但作为一篇面向嵌入式 FPGA 的四页工程架构论文，**7.5 分的创新性配合目前的实现与验证深度，已经具有合理的发表竞争力。**

---

# 六、LaTeX 与 ESL 投稿规范验收

## 6.1 静态语法检查

| 检查项目 | 结果 |
|---|---|
| R2 两处正文未转义 `&` | 已修复 |
| 花括号数量 | 314 对，匹配 |
| 数学模式 `$` 数量 | 258，偶数 |
| 未定义参考文献键 | 0 |
| 未定义交叉引用 | 0 |
| Table I 列数 | 11，一致 |
| Table II 列数 | 6，一致 |
| 引用的 Fig. 2 PDF | 已存在并纳入 Git |
| 原始 LaTeX 实际编译 | **未完成** |
| 四页限制 | **未确认** |
| Overfull hbox 与表格越界 | **未确认** |

本机没有发现可直接运行的 `pdflatex` 或 `tectonic`，因此本轮能确认静态检查结果，无法确认最终 PDF 状态。

尤其需要关注：

- Table I 是 11 列跨栏表格。
- Table II 是单栏六列表格，存在较明显的超宽风险。
- Fig. 1 将五个流水线模块横向压缩到单栏，最终字号可能偏小。
- 正文和参考文献能否全部容纳在四页内。

## 6.2 官方投稿要求中还有两项需要处理

IEEE ESL 当前官方作者指南明确要求：

- 初投稿最多 **4 页**，包含图片、表格和参考文献。
- IEEE Transactions 双栏、10 pt。
- 最多 **5 个关键词**。
- 论文中包含 AI 生成内容时，需要按要求披露工具及其用途。
- 视频图形摘要在初投稿阶段无需提供，后续 Minor Revision 阶段需要准备。

来源：[IEEE ESL 官方 Author Instructions](https://ieee-ceda.org/publication/esl/esl-author-instructions)。

当前论文有 **7 个关键词**，应压缩为 5 个。建议保留：

> CORDIC, FPGA, scaling-free architecture, hyperbolic functions, unified architecture.

另外，应在正式投稿前核实实际 AI 使用情况并按官方要求添加披露。当前作者单位也需要补全真实机构信息，删除占位性质的收稿日期。

---

# 七、R2 第五项验收：复现链与工程洁净度

| 第二轮遗留项 | R3 状态 |
|---|---|
| `verify_ila_capture.py` 旧模型参数 | 已修复 |
| `app_benchmark.py` 旧 `bias_comp` 接口 | 已修复 |
| 矩阵报告解析失败自动填零 | 已修复 |
| Vivado 原始报告未归档 | 已修复 |
| SAIF 加载失败仍继续计算 | **仍存在** |
| 工程绝对路径依赖 | **仍存在** |
| ILA 报告自动生成完整性 | **部分完成** |
| 六配置全域 RTL 验证 | **D 缺失** |

还有三个细节值得处理。

### 1. SAIF 功耗证据

[scripts/vivado_matrix.tcl](scripts/vivado_matrix.tcl#L52) 仍在 `read_saif` 失败后打印警告并继续执行。

六组 100 MHz 原始功耗报告的内部节点活动置信度均为 Medium，E 报告明确指出内部节点用户指定活动比例不足 25%。

因此建议继续使用：

> Vivado-estimated dynamic power

并避免把 54.9% 的功耗改善描述成实际硅片测量结果。

### 2. ILA 报告生成器

当前 `verify_ila_capture.py` 重新运行后，不能自动生成归档报告内全部新增信息，包括 bitstream SHA256 和 Config E 的完整描述。

建议让哈希、版本和采样范围由脚本根据实际文件自动生成。

### 3. 多通道扩展数据

论文中的 0.784 GSPS 与 1.497 GSPS 可以追溯到已有的 [scalability_table.md](results/tables/scalability_table.md)。

但是，这些数字仍然没有证明来自新版 Config E。

四页篇幅有限，我建议直接删除这句话，或者明确标为早期架构扩展实验。没有必要为它重新开展大规模实验。

---

# 八、第二轮五项收尾清单最终验收

| R2 收尾任务 | R3 完成度 | 结论 |
|---|---:|---|
| 统一 ceil 阈值并完成 RTL 穷举 | 95% | 核心通过，D 尚缺 |
| 新版 Config E 边界 ILA | 95% | 通过，采样范围需修正 |
| SOTA 与创新性论述 | 85% | 基本通过，分类仍需核实 |
| LaTeX 编译与四页压缩 | 70% | 静态检查通过，尚未实编译 |
| 结果生成与可复现性 | 85% | 主要问题解决，部分报告仍属旧版 |

---

# 九、投稿前最后一轮整改清单

按优先级排列。

| 优先级 | 遗留事项 | 是否需要重新做硬件实验 |
|---|---|---|
| **P0** | 使用最新 ceil RTL 重新实现 A、B、C、F，刷新矩阵 | Vivado 实现 |
| **P0** | 修正 E 关键路径仍在前端、D 为 17 级逻辑的描述 | 否 |
| **P0** | 完成 IEEEtran 实际编译，确认四页和表格宽度 | 否 |
| P1 | 给 D 加入 91,271 码 RTL 采集和模型比较 | xsim |
| P1 | 修正 Tang 的 Scale-Free 标签及其他未经确认的特征 | 否 |
| P1 | 修正 ILA 扫描范围、极值和象限边界描述 | 可选重新采集 |
| P1 | 将关键词减少至 5 个，完善单位及必要披露 | 否 |
| P2 | 圆周残差添加量化容差 | 否 |
| P2 | 清理绝对路径、SAIF 失败处理和报告生成器 | 否 |
| P2 | 删除或注明旧版八通道数据 | 否 |

**除此之外，我不建议继续增加任何新的硬件实验方向。**

不需要再增加：

- 32 位版本。
- AXI4-Stream 包装。
- 更多 FPGA 器件。
- 神经网络完整推理实验。
- ASIC 综合数据。
- 更多微旋转算法变体。
- 新的复杂误差补偿机制。

这些方向适合后续扩展论文，对当前 ESL 四页论文的边际收益已经有限。

---

# 十、模拟 IEEE ESL 审稿人最终意见

> **Recommendation: Minor Revision**
>
> The manuscript presents a resource-efficient unified circular and hyperbolic CORDIC architecture targeting embedded FPGAs with constrained DSP and BRAM availability. The combination of LUT6-aligned coarse rotation, residual recoding, static pruning, and comparator-based range reduction achieves a competitive area–latency–accuracy tradeoff.
>
> The exhaustive fixed-point evaluation and FPGA ILA measurements substantially strengthen the experimental evidence. The proposed implementation demonstrates meaningful improvements over both a pre-scaled conventional CORDIC and a fabric-only PWL baseline.
>
> Before publication, the authors should ensure consistency between the revised range-reduction RTL and all reported implementation results, correct the critical-path interpretation, clarify several architectural comparisons with prior work, and verify compliance with the journal's formatting requirements.
>
> The remaining issues appear addressable without fundamental architectural changes.

---

# 最终结论

**如果你问我，这个项目的工作量到底够不够投 IEEE ESL？**

够。

**如果你问我，目前的核心技术成果有没有达到论文发表所需要的工程质量？**

达到了。

**如果你问我，现在是否已经可以直接点击 Submit？**

还差最后一次有针对性的实验同步和论文校核。

| 阶段 | 审稿判断 | 投稿就绪度 |
|---|---|---:|
| R1 `45f1061` | Reject | 55% |
| R2 `3e7b857` | Major Revision | 78% |
| **R3 `5502ec3`** | **Minor Revision** | **88%** |
| 完成矩阵同步、事实修正和四页编译后 | 预计具备正式投稿条件 | **94%～96%** |

最后一行是整改成功后的预期值。

从 FPGA 架构师角度，我建议现在冻结核心 RTL。从审稿人角度，我认为目前最有价值的工作是确保论文每一项数字和因果解释，都能经得起审稿人打开原始报告逐行核对。

**当前工作的主要风险已经从架构正确性转移到了实验版本一致性和论文表达严谨性。**

本轮为只读审核，没有修改工程、覆盖已有的未跟踪第三轮报告、重新布局布线、烧录板卡或提交 Git 变更。