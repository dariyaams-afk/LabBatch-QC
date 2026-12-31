# 从 SERS 波数与强度到整批留出

## 可回答的问题

已知加标浓度跨越六个数量级，直接在 nM 上拟合直线合适吗？这里用同一组实测峰面积，分别验证原浓度轴和论文所述的对数浓度轴。只研究 AITC 水基质标准。**所有浓度已知，没有未知样**。含真实未知样及平行测定的案例见 [Hg²⁺](../hg/README.md)。

## 来源

Seong Youl Lee, Hyunseob Lim & Ji-Hyoung Ha (2026). *Data and analysis code for headspace SERS detection of allyl isothiocyanate and dimethyl trisulfide in kimchi cabbage juices with single-core Au@ZIF-8 nanoparticles*. Mendeley Data V1, 17 Dec 2026. [DOI 10.17632/fdkcn5m5fh.1](https://doi.org/10.17632/fdkcn5m5fh.1) · [数据页](https://data.mendeley.com/datasets/fdkcn5m5fh/1) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。本目录数据和转录按该许可使用。变更包括裁取波数窗口、添加格址、重排、按基底平均、对数坐标变换、另作等权复算及绘图。未移植或执行随附研究代码，未宣称作者认可。

[校验脚本](../../../verification/sers.py)固定原归档与三个工作簿、积分表及本地摘录的 SHA-256。原始 `JAFR-D-26-03850_Supplementary_Data_and_Code.zip` 为 42,821,711 字节，摘要 `75da735f953c456943ddc09c4aa92714bd308024f2553de0a000c3b1fb74c9ee`。使用归档的 `jafr_r1_analysis/raw/single_AuZIF-8_peaks_Batch{1,2,3}.xlsx` 的 `AITC_물` 表以及 `data/band_areas.csv`。跳过合成数据生成器、混合物、DMTS、空白和汁液表。作者说明汁液表有浓度标记方向问题。本案例仅取未列入倒序修正名单的水表。

| 数据 | 本地保存内容 |
|---|---|
| [B1](B1.csv)、[B2](B2.csv)、[B3](B3.csv) | 每份含原工作表行号、A 列 Raman shift 和 C:AK 的 35 组强度列，完整保留 2060–2225 cm⁻¹ 范围的原始数值文本。B 列裸基底不进入正浓度标曲 |
| [areas.csv](areas.csv) | 公开积分表中 water、AITC、正浓度的 105 行，添加 source_row。保留原分析物、基质、批次、基底、位置、列名和浓度 |
| [aitc_log.csv](aitc_log.csv) | 每批 7 个基底，每基底五个位置取平均，共 21 条已知标准。每条 ID 是原 substrate_id。x 为 log₁₀(c / 1 nM)，对应 0 至 6 |

## 复算流程

1. 按升序排列波数。用 2060–2085 与 2200–2225 cm⁻¹ 两个窗口内的 (波数均值，强度均值) 连接局部基线。从实测强度减去这条线，使用 2100–2185 cm⁻¹ 范围内的实测节点作带符号梯形积分。边界不额外插值，无平滑或归一化。算法口径来自原归档 README、config 和单物质峰面积说明。对照的响应为各条光谱的面积，单位在本例标作积分面积（仪器计数乘 cm⁻¹）。
2. 用 70 位 Decimal 核对全部 105 条，逐条绝对误差要求低于 10⁻⁷ 面积单位。另一条路径通过独立 MoonBit 工程调用 `moonspectralprep` 扣基线和积分，使用同一容差。保留两种误差的实测日志。标曲 CSV 按作者表的十进制面积求均值。下游按自己重算的面积求均值，允许末位差异。
3. 实验单位为一组基底和样品瓶。五个空间位置先平均，不能把 105 个位置当作 105 次独立重复。液相加标浓度分别为 1、10、100 nM 和 1、10、100 μM 以及 1 mM。对数轴上的 0 是 1 nM，不能当成空白。对数误差不直接解释为 nM。
4. 整批留出时，每折用其余 14 个基底拟合，预测该批 7 个已知水平的响应。合并三折 21 个预测误差，在相同响应轴上算 RMSE。另按相同浓度的三个基底一起留出，保留两个端点及五个内部水平的逐次反算。两种拆分回答不同问题。

| 等权带截距模型 | 全部标准点的 R² | 整批留出响应 RMSE | 整水平留出内部 MAE |
|---|---:|---:|---:|
| c（nM） | 0.458093 | 3304.743 | 371269.420 nM |
| log₁₀(c / 1 nM) | 0.964279 | 1009.812 | 0.277270 对数单位 |

两个 MAE 的横轴不同，比较模型看同单位的响应 RMSE。这里只对照本数据集下两种预先声明的轴，没有重现原研究的所有加权策略、分类器或检出限估计。信号强度仅在相同采集条件下有意义。不能外推到其他基质、自然储藏样或新仪器。

~~~sh
moon build
python3 verification/sers.py
moon run cmd/main -- --file examples/public/sers/aitc_log.csv --format validation
moon package --list
python3 verification/downstream.py --all
~~~

第一条脚本默认使用已固定的原始窗口摘录。外部复验可加 `--archive /path/to/JAFR-D-26-03850_Supplementary_Data_and_Code.zip`。下游需要下载三个固定版本的公开依赖或指定已校验的 ZIP 缓存。见[独立工程](../../../downstream/README.md)和[生成的报告](../../reports/aitc_log.html)。
