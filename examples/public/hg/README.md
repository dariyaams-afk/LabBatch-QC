# 同一组三次读数，为什么一种模型计入而另一种排除

**结论**　对样品 S2，加标 3 mg/L 后的三条吸光度，在带截距 OLS 模型上全部超过 5 mg/L。按另一批标准的重复性做加权敏感性分析，三条读数都落回区间。加权后，S2 内部标准的整水平留出误差反而增大。需要复核标曲形态与权重依据，不能按计入次数选择模型。

## 来源和使用范围

Yasmin Nur Fadhilah, Hermin Sulistyarti & Adam Wiryawan (2026). *Dataset on Green Synthesis and Analytical Performance Data of Silver Nanoparticles from Pomegranate Peel Extract for Mercury (II) Detection in Skin Whitening Creams*. Mendeley Data, V1. [DOI 10.17632/b2g644nf5z.1](https://doi.org/10.17632/b2g644nf5z.1) · [数据页](https://data.mendeley.com/datasets/b2g644nf5z/1) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)。原数据及本目录转录按该许可提供。本项目重排、增加标识、构造敏感性权重、重新拟合和绘图，作者未参与本软件验收。

使用 `Sample and Recovery Measurement.xlsx`（74,646 字节，文件 ID `e3d2f61c-91ff-4c47-9960-6b3587784228`）。原件 SHA-256 为 `38031e3b8220fec6468543f0a2dfd33a4f68a04d75a8c0cf738f23c6d400d2ef`。原站归档包含其他实验。仓库保留本案例用到的 60 条测量原值、对应的核对列、来源表名、标签与格址，未转载隐藏表、打印机设置或工作簿个人元数据。

作者使用银纳米颗粒、UV–Vis 和 1 cm 石英池，数据集说明仪器为 Shimadzu UV-1800，扫描范围 300–700 nm。选取的工作表未在这些读数旁标明定量波长，不从其他优化表猜测。x 为测定液 Hg²⁺ 浓度（mg/L），y 为吸光度 Abs（无量纲）。不换算样品原物含量，不推断健康风险。重复指单元格中标为 1、2、3 的平行读数，原表不足以确认每次均为独立制样。

## 五分钟复验

在仓库根目录运行下列命令。Windows 可将 `python3` 换为 `py`。最后一条会创建新目录，请勿覆盖已有结果。

~~~sh
moon build
python3 verification/hg_source.py
python3 verification/case_study.py --out _build/hg-review
~~~

在 `_build/hg-review` 打开 `hg_s2.html`，点击 S2+3。对照 `hg_s2_wls.html` 和 `comparison.json`。先看有效数与失拟，再查折内估计和原始行。`comparison.json` 包含两批两模型、加标增量与六次整水平留出。脚本把 12 份完整报告与仓库副本逐字节比对。只想快速看一份时运行

~~~sh
moon run cmd/main -- --file examples/public/hg/hg_s2.csv --curve-id Hg-S2-OLS --rsd 5 --min-replicates 3 --x-unit mg/L --y-unit Abs --format html --out hg.html
moon run cmd/main -- --file examples/public/hg/hg_s2_wls.csv --model wls --format validation
~~~

直接命令没有长来源备注，完整带署名报告由 `case_study.py` 写出。也可在[离线应用](../../../web/LabBatch-QC.html)点击页首的 `S2+3` 和图表下的「OLS / WLS 留出对照」。

### 原件核验

~~~sh
python3 verification/hg_source.py --download
python3 verification/hg_source.py --xlsx "Sample and Recovery Measurement.xlsx"
~~~

两种方式任选。前者只请求 Mendeley 公共 V1 归档，后者读取本地原件。站点暂时拒绝下载时可从数据页取得。程序验证 SHA-256 后只读 ZIP/XML，逐条比对原始表和分析表，不执行工作簿公式。默认离线检查的是已固定摘要的[原值摘录](raw_cells.csv)，不会把它标作重新下载。

| 两份 CSV 的行 | 原始表 Raw S1 / Raw S2 | SMPL 1 | SMPL 2 | 分析含义 |
|---|---|---|---|---|
| 2–19 | B1:B18 | A5:A10 浓度，B5:D10 吸光度 | 同左 | 0 至 5 mg/L，6 水平各 3 次，全部保留 |
| 20–22 | E1:E3 | C18:C20 | C18:C20 | 未加标未知样 S1 或 S2 |
| 23–31 | E5:E13 | C25:E27 | C26:E28 | 依次加标 1、2、3 mg/L，各 3 次，按添加量分组 |

* 零加标行引用原样，不重复计数。添加量只进入 ID，严禁当作加标后总浓度或校准标准。每批单独拟合，绝不混用未知样。
* **来源疑点**　Raw S2 的 D5:D13 原标签以 `s1.` 开头。九个数值逐个匹配 SMPL 2 的加标表。本例按该表分组并保留原标签。归属仍有待作者确认，不能据此认定样品身份。未加标 S2 的三条记录不涉及这处冲突。
* XML 的 `1.1439999999999999` 等浮点写法保存在 `raw_cells.csv`。输入 CSV 统一写为三位小数。脚本检查原值与三位写法转成 binary64 完全相同，十进制差小于 2×10⁻¹⁶。三位格式不构成仪器分辨率证明。
* 原表 B11、B12 用空白均值减各水平均值的 ΔAbs 做回归。每水平等重复数，使本项目 OLS 斜率的负值和「空白均值减本项目截距」分别对上原表两系数。原表 E18:E20 另用固定除数 0.108、0.1173，未代入该拟合截距。按原表公式两均值为 0.336420、2.270531 mg/L。本例用 18 个原始标准点拟合带截距负斜率直线，不将原表计算值当作真值或擅改为另一结果。

## 复算结果

示例阈值为 RSD 5%、至少三次有效测定。S1+1 的 OLS RSD 为 5.5333%，说明在区间内仍可能触发重复性检查。S2+3 在 OLS 下三个估计分别约为 5.13293、5.14928 和 5.12475 mg/L，JSON 保留预测，`used` 和组均值缺省。WLS 的组均值为 4.95708 mg/L。**原样真值未知**。

| 批次与输入 | 斜率 | 未加标均值 (mg/L) | RSD (%) | 失拟 F (4,12) | 内部 MAE (mg/L) | 内部 RMSE (mg/L) |
|---|---:|---:|---:|---:|---:|---:|
| [S1 OLS](hg_s1.csv) | −0.108914 | 0.362743 | 3.8664 | 45.19 | 0.152527 | 0.180417 |
| [S1 WLS](hg_s1_wls.csv) | −0.108170 | 0.354086 | 3.9882 | 25.92 | 0.131724 | 0.157105 |
| [S2 OLS](hg_s2.csv) | −0.122276 | 2.327803 | 1.4053 | 690.08 | 0.187960 | 0.204052 |
| [S2 WLS](hg_s2_wls.csv) | −0.124075 | 2.189925 | 1.4721 | 687.86 | 0.258779 | 0.289902 |

每次移去一个浓度的三条标准记录，用剩余 15 条重新拟合。误差只汇总 1、2、3、4 mg/L 的 12 个内部已知读数，对照两端留出结果另列。以已知浓度为参考，MAE 是绝对误差均值，RMSE 是均方误差平方根。各次训练集有重叠。加标增量回收按 `100×(加标组均值−原样组均值)/添加量` 计算，仅在两组各有三条有效测定时列出。该描述量不能替代回收率验证。

### 权重从哪里来

对目标批的每一水平，只取**另一批**同水平的三条标准读数。以千分之一 Abs 为整数单位，令 S 为三个两两差的平方和，则样本方差为 S/6。取六个 S 的最小公倍数除以各 S 作为同水平每行的正权重。以目标批的留出误差选择权重会造成信息泄漏，因此脚本在留出之前固定权重，不使用目标批未知样及加标结果。

| 目标 | 估计来源 | 0 | 1 | 2 | 3 | 4 | 5 mg/L |
|---|---|---:|---:|---:|---:|---:|---:|
| S1 | S2 | 117 | 91 | 63 | 819 | 39 | 273 |
| S2 | S1 | 100048 | 7696 | 1776 | 18759 | 8112 | 75036 |

每个估计只有 2 个自由度。两批是否共享方差结构未经证明。两张表互作外部参照，不能当作两次独立确认。WLS 的 F 只作描述。平方和、R² 会因权重改变，不直接跨模型作排名。强烈的失拟信号要求进一步核对工作区、基质效应和模型。此处不计算置信区间或自动判定方法通过。

[转录与权重脚本](../../../verification/hg_source.py) · [独立核对和重拟合](../../../verification/case_study.py) · [标曲数学约定](../../../docs/NUMERICS.md)
