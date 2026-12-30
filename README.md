# LabBatch-QC

[![GitHub Actions](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml/badge.svg)](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml) · [Mooncakes](https://mooncakes.io/docs/dariyaams-afk/qc) · [Apache-2.0](LICENSE) · [数值约定](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/NUMERICS.md) · [English quick start](#english-quick-start)

**一张 CSV，查清每次测定为什么被计入，为什么需要复核。** LabBatch-QC 是用 MoonBit 编写的离线实验批次工具库和命令行程序。它拟合带截距标曲，记录每个标准点的残差，反算未知样，按样品汇总有效复测，再导出 JSON、可编辑 CSV 或含图表的 HTML。计算和导出均不需网络，也不上传实验数据。

假设一条 UV–Vis 标曲是 y = 0.1x + 0.1，浓度范围为 0–2 mg/L。0.100 是下端点，0.099 已经在区间外。旧版曾把前者反算为 −4.16×10⁻¹⁶ 并误删出有效统计。新版保留每次直接反算，用输入的十进制数字精确判定区间，不给工作范围添加固定余量。

## 五分钟跑通

按[官方安装指南](https://www.moonbitlang.com/download/)安装工具链。需要 **moonc ≥ 1.0.0-rc3**。首选 Wasm，无需外部 Mooncakes 依赖。下列命令在 Bash 与 PowerShell 中均可逐行执行。

~~~sh
git clone https://github.com/dariyaams-afk/LabBatch-QC.git
cd LabBatch-QC
moon version --all
moon check --deny-warn
moon build
moon test
moon run examples/import_demo
moon run cmd/main -- --file examples/uv_vis.csv --rsd 5 --min-replicates 3 --curve-id UV-A --x-unit mg/L --y-unit Abs --format html --out uv-check.html
~~~

用浏览器打开当前目录下的 `uv-check.html`。先看“平行样质控”，点击样品 ID 跳到原始测定，最后展开底部的 CSV 行。已有同名文件时程序拒绝覆盖，请指定新文件名。命令行中的 `--` 分隔 Moon 与应用自己的选项。

| 合成 UV–Vis 样品 | 计入 / 总数 | 可核查的结果 |
|---|---:|---|
| UV-01 | 3 / 3 | 均值 0.753333… mg/L，RSD 约 2.03%，不触发分组规则 |
| 端点,复测 | 2 / 2 | 0.100 与 0.300 均在区间内。平均 1，样本 SD 为 √2，同时提示欠测与 RSD 超限 |
| UV-low、UV-high | 各 0 / 1 | 0.099 与 0.301 分别低于、超过浓度边界，保留行和反算结果，不报告组均值 |
| UV-single | 1 / 1 | 均值 1.4 mg/L。缺少样本 SD 与 RSD，提示欠测 |

“端点,复测”刻意把两个端点放进同组，用来说明可内插与重复性好是两回事。真实实验只应把同一样品的平行测定放在同一 ID 下。

## 选择输入和输出

~~~csv
kind,id,concentration,response
standard,S0,0,0.1
standard,S1,1,0.2
standard,S2,2,0.3
sample,"瓶号A,左",,0.1
sample,"瓶号A,左",,0.3
sample,"瓶号A,左",,0.301
~~~

* 一批一条直线，一组浓度单位和响应单位。表头顺序固定。至少 3 行 `standard`，浓度非负，至少两个水平，响应有变化且斜率非零。标准 ID 可重复，每行等权。只有标准行时也能出报告。
* `sample` 的浓度必须留空。相同 ID 即使交错出现也归一组，区分大小写。响应为有限十进制数。没有记录的样品无法凭空推断，欠测针对文件中出现的 ID。
* 支持 UTF‑8、文件开头的 BOM、LF/CRLF、空白行、带逗号或换行的引号字段、双引号转义 `""`。引号外去外围空格，ID 的引号内保留空格。十进制点为 `.`，可用 e/E。数值最多 96 字符，显式指数绝对值不超过 400。空 ID、错列、非法数、无法表示的输入及不闭合引号会报行号，坏批次不输出半份统计。
* 出错返回码为 2。产生了复核标志的有效报告返回 0。报告中的“有效”专指参与统计的资格，仍需复核方法和仪器条件。

~~~sh
moon run cmd/main -- --file examples/parallel_qc.csv --rsd 5 --min-replicates 3 --format csv --out review.csv
moon run cmd/main -- --file examples/fluorescence.csv --curve-id FL-A --x-unit µmol/L --y-unit a.u. --format json --out trace.json
moon run cmd/main -- examples/known_line.csv 5 3
moon run cmd/main -- --help
~~~

| 选项 | 含义 |
|---|---|
| `--file PATH`、`--file -` | 读取文件或标准输入。单个普通 .csv 路径可省去选项。含逗号的路径请显式用 `--file` |
| `--text TEXT` | 直接传 CSV 文本。保留旧用法 `CSV_TEXT [百分比 [最少次数]]`。无参数运行内置合成批次 |
| `--rsd 10` | RSD 百分比上限，非负且可回读。只有严格大于才超限 |
| `--min-replicates 2` | 要求的最少有效测定数，整数且 ≥ 2 |
| `--curve-id C1` | 本批标曲标识，写入每一条反算判断 |
| `--x-unit`、`--y-unit`、`--note` | 可选的浓度单位、响应单位和来源说明。仅作标注，不转换单位 |
| `--format json`、`csv`、`html` | JSON 是默认输出。CSV 每个观测一行。HTML 可离线查看和打印 |
| `--out PATH` | 新建 UTF‑8 文件，不覆盖。省略时写至标准输出 |

保留的文本用法见下。大文件请走路径模式，避免操作系统参数长度限制。

~~~sh
moon run cmd/main -- "$(cat examples/known_line.csv)" 5 3
~~~

~~~powershell
moon run cmd/main -- (Get-Content -Raw -Encoding UTF8 examples/known_line.csv) 5 3
~~~

Wasm 默认通过 moonrun 运行。Native 需要 C 工具链，Windows 用配有 Windows SDK 的 MSVC x64 开发者终端。JS 文件模式用 Node.js 22.13+。Wasm GC 可运行库、文本 CLI 和报告渲染，rc3 的 core/async/fs 不支持该目标，文件参数会明确报错。

## 复核一份报告

[三组合成输入与命令](examples/README.md) · [已生成报告目录](https://github.com/dariyaams-afk/LabBatch-QC/tree/main/examples/reports) · [公开吸光度数据及许可](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/README.md)

| 实验问题 | 证据 |
|---|---|
| 这条直线如何得到 | `fit` 的 n、斜率、截距、R²、min_x、max_x 和 `standards` 每一行的 observed、predicted、residual |
| 直线是否适用 | `trace.diagnostics` 包含水平数、残差 SD、SSE、纯误差、失拟平方和、自由度与可计算的 F。没有同浓度复测时不提供 F |
| 哪条记录用了哪条标曲 | `trace.records` 按原顺序保存首末行、结构化观测和原始 CSV 记录。每个 `trace.decisions` 条目与同位置的 `samples` 一一对应，带 row、curve_id |
| 为什么一个反算结果没进均值 | `samples[].concentration` 是直接浮点反算。决策的 estimate 为精确式的舍入显示值，used 仅在纳入时存在。结合 position、reason、classification_changed 和 flag 复核 |
| 哪些组需复查 | `quality` 按首次出现排序，含 n_total、n_valid、mean、sd、rsd_percent、flags。阈值随报告保留，缺失的可选字段表示不可用 |
| 应如何读 CSV | 负数保持数值。可能被表格软件解释成公式的文本前加单引号。含前导零的编号请以文本导入。以 JSON 的 raw_record 核对未经表格软件转换的内容 |

[字段和标志说明](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/CONTRACT.md) · [公式、数据精度和失败边界](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/NUMERICS.md)

## 导入 MoonBit 工程

在独立工程根目录通过 [Mooncakes 模块页](https://mooncakes.io/docs/dariyaams-afk/qc) 核对可用版本。下面的安装命令需要注册表存在 **0.2.0**。可先运行本仓库的 [import_demo](examples/import_demo/main.mbt)，无需注册表即可核对接口。

~~~sh
moon add dariyaams-afk/qc@0.2.0
~~~

新建一个最小可执行工程。将下面两段分别保存为 `moon.pkg` 和 `main.mbt`，执行 `moon run .`，即可看到一份 HTML 报告的源码。已有库项目只需补相应的 import。

~~~moonbit
import {
  "dariyaams-afk/qc",
  "dariyaams-afk/qc/report",
}

pkgtype(kind: "executable")
~~~

~~~moonbit
fn inspect_batch(text : String) -> Result[String, String] {
  match @qc.audit_csv(text, 5.0, 3, curve_id="UV-A", x_unit="mg/L", y_unit="Abs") {
    Ok(batch) => Ok(@report.html(batch))
    Err(problem) => Err(problem)
  }
}

///|
fn main {
  let data =
    #|kind,id,concentration,response
    #|standard,S0,0,0.1
    #|standard,S1,1,0.2
    #|standard,S2,2,0.3
    #|sample,T,,0.3
    #|sample,T,,0.301
  match inspect_batch(data) {
    Ok(html) => println(html)
    Err(problem) => println(problem)
  }
}
~~~

* 原接口 `parse_csv`、`fit`、`analyze`、`run_csv` 及六个原公开结构的字段不变。旧程序可继续使用。**数值结果会因修复而改变**，尤其是边界、残差和统计量。
* `audit_csv` 直接使用原始十进制值。先转成 Double 再调 `analyze` 或 `audit` 时，以最短十进制回读值计算，无法恢复已经丢失的位数。
* `Calibration::from_csv` 或 `from_standards` 只接收标准行。用 `curve.estimate("0.14", id="X", row=7)` 反算单条新读数，或用 `curve.audit_samples` 独立统计多批次。标曲不重拟合。
* [核心接口](pkg.generated.mbti) 和 [报告接口](report/pkg.generated.mbti) 由 `moon info` 生成。把返回的记录数组视为只读，保持与行号、决策的对应关系。

## 核心方法与证据

最小二乘使用截距，响应为因变量。MoonBit BigInt 在十进制整数坐标上计算斜率、残差、逆算和区间差的符号。最终写出 Double 前按最近值舍入，中点取偶数。每组按有效次数计算均值、样本 SD（分母 n−1）、RSD = 100 × SD / |均值|。零均值不报告 RSD。只有一次有效测定时仅报告均值。

* [独立核对程序](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/README.md)用 Python 有理数、成对割线和成对差异检查编译后的程序。范围判定与标志必须逐项相同。数值测试容差 1 ULP 不参与外推判定。
* [Dai 的六点吸光度表](https://doi.org/10.17632/6wyth849b8.1)与 [NIST Norris 的 36 个观测](https://www.itl.nist.gov/div898/strd/lls/data/Norris.shtml)提供独立对照。前者逐点留出时，两端被标为外推。后者核对斜率、截距、R²、残差平方和与残差 SD。[实测记录](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/VALIDATION.md)。
* 对比通用 CSV、统计和实验质控包，新增价值集中在从原始行经标曲、反算与筛选一直到复测汇总的可追溯路径。[生态对照](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/ECOSYSTEM.md)。

单条直线不适合所有 SERS 或荧光数据。本工具可检验指定工作区内的内插、残差与重复性，不自动选择最佳区间，不把高 R² 作为线性充分证据。当前未提供加权拟合、LOD/LOQ、方法不确定度或自动剔除。不得用于医疗诊断、合规认证或代替研究者判断。

## 测试与贡献

~~~sh
moon check --deny-warn
moon test --target all
moon test --target all --release
moon fmt --check
python3 verification/gate.py --clean
~~~

完整流程在干净的 Git 检出中执行，需要 Python 3.10+、Node、C 编译器。Windows 可将 python3 换成 py。CI 与本地使用同一脚本，包含故意引入 10 类错误的测试、报告重建、归档检查及临时回环注册表安装。回环安装与公网发布分开核验。

[参与贡献](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/CONTRIBUTING.md) · [版本记录](CHANGELOG.md) · [来源与 AI 辅助说明](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/PROVENANCE.md) · [历史申报稿](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/PROJECT_PROPOSAL.md)

程序采用 [Apache-2.0](LICENSE)。核心、CLI 及渲染器只使用 MoonBit 标准库，Node 仅提供 JS 目标的本地文件适配。项目使用 AI 协助实现、设计测试与编写文档。公开数据按各自许可处理，贡献时请只提交有明确授权或合成的材料。

## English quick start

An offline MoonBit library and CLI for linear calibration and replicate QC. Run `moon run cmd/main -- --file examples/uv_vis.csv --format html --out review.html`. One batch uses one curve. Decimal comparisons decide inclusion without widening the calibrated interval. Each reading keeps its raw inverse, eligibility and source row. Inspect residuals and method assumptions before using a result. No automatic certification, diagnosis, or detection-limit estimate.
