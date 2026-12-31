# LabBatch-QC

[![GitHub Actions](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml/badge.svg)](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml)　[Mooncakes](https://mooncakes.io/docs/dariyaams-afk/qc)　[Apache-2.0](LICENSE)　[English](#english)

**三次读数都很接近，为什么一条也不能计入？** LabBatch-QC 用 MoonBit 将原始测量、标曲、反算、平行样质控和可打印报告连在一起。回到每一行，能看到模型、估计值、是否计入以及原因。

**[下载单文件复核台](https://github.com/dariyaams-afk/LabBatch-QC/raw/refs/heads/main/web/LabBatch-QC.html)**　[文件页](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/web/LabBatch-QC.html)　[构建与 Pages 部署](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/web/README.md)　[实验来源](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/hg/README.md)　[90 秒演示](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/DEMO.md)

首次体验无需安装。本地检出直接打开 `web/LabBatch-QC.html`，下载后双击 HTML，选 **Hg²⁺ 测定 · 样品 S2**，点页首 **S2+3**，再打开 **OLS / WLS 留出对照**。浏览器运行实际编译的 MoonBit 模块，无远程计算、分析埋点或云端存储。网页和 CLI 共用导出器。源码版本 0.3.0，注册表可用版本以模块页为准。

| 同一批公开 UV–Vis 读数 | OLS 等权 | WLS 显式加权 |
|---|---:|---:|
| S2 原样均值，mg/L | 2.32780 | 2.18992 |
| 加标 3 mg/L 后计入 | **0 / 3** | **3 / 3** |
| 整水平留出内部 MAE，mg/L | **0.18796** | **0.25878** |

额外计入的三条读数不足以证明模型更准。S2 的加权留出误差更大，另一批 S1 却更小。两批都需要复核失拟。[Fadhilah 等的原始工作簿](https://doi.org/10.17632/b2g644nf5z.1)中，S2 加标标签存在冲突，案例保留原标签和两张表的单元格地址。WLS 仅用另一批标准点的重复性估计权重做敏感性分析。未知样真值没有公开。数据按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 转录和重绘。

![复核台中的整水平留出对照](https://raw.githubusercontent.com/dariyaams-afk/LabBatch-QC/main/docs/images/holdout.png)

## 五分钟复现

安装 [MoonBit](https://www.moonbitlang.com/download/)，要求 moonc ≥ 1.0.0-rc3。核心没有第三方依赖。在仓库根目录执行以下命令，Windows 可将 `python3` 换成 `py`。

~~~sh
moon version --all
moon check --deny-warn
moon build
moon test
python3 verification/hg_source.py
python3 verification/case_study.py --out _build/hg-review
~~~

打开 `_build/hg-review/hg_s2.html` 和 `hg_s2_wls.html`。查看第 29–31 行的 0.536、0.534、0.537 三次原始吸光度和反算决策。在 `comparison.json` 核对 24 次整水平留出。输出目录需为新目录。命令默认离线使用原始单元格摘录，`python3 verification/hg_source.py --download` 可联网核查原始工作簿的 SHA-256 和全部 60 组格值。

另有[顶空 SERS 加标水样](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/sers/README.md)，从三个工作簿的 105 个空间测点重算积分，按基底平均为 21 个已知标准。`python3 verification/sers.py` 比较浓度轴和对数浓度轴在整批留出时的响应误差。还有 [Dai 的六点 Pb²⁺ 表](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/README.md)以及 [NIST Norris 独立数值对照](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/README.md)。这些校准数据与真实未知样、合成压力测试分别记录。

## 判界、验证和报告

* **十进制原始值决定区间。** 在[合成反例](examples/edge_wls.csv)中，标准点 (0,1)、(1,4)、(2,5) 的权重取 1、2、1，直线为 y = 2x + 1.5。三条响应都显示为 1.5。直接反算若只用浮点数，会全部当成下端点。BigInt 精确比较保留差别。
* **整水平留出。** 每次同时移除同浓度的所有标准行。通过减去该水平的六个加权和更新模型，记录新工作区、预测、误差和失败原因。困难的内部预测不会静默消失。
* **模型复用。** 同一条标曲可以反算不同批次的十进制样品。可选的[单次 95% 反算区间](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/INTERVAL.md)需要声明独立正态误差和相对精度，遇到弱斜率、零残差或区间越界时给出不可计算原因。默认关闭。

| 原始十进制响应 | 直接浮点浓度 | 精确位置 | 统计采用 |
|---|---:|---|---|
| `1.49999999999999999999999999999` | 0 | 低于下界 | 缺失 |
| `1.5` | 0 | 下端点 | 0 |
| `1.50000000000000000000000000001` | 0 | 内部 | 5 × 10⁻³⁰ |

[实际反例输出](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/reports/edge_wls.json)　[0.1 端点历史失败](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/tests/regression/baseline_0a27564.json)　[数学推导](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/NUMERICS.md)　[结构与标志](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/CONTRACT.md)　[架构图](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/ARCHITECTURE.md)

## 处理自己的批次

一批一条带截距直线。默认 OLS 使用 `kind,id,concentration,response`。WLS 需显式传 `--model wls` 并给出第五列。标准点权重必须为严格正的十进制数，不自动使用 1/x 或 1/x²。样品浓度及权重必须留空。

~~~csv
kind,id,concentration,response,weight
standard,S0,0,1,1
standard,S1,1,4,2
standard,S2,2,5,1
sample,"瓶号A,左",,1.5,
sample,"瓶号A,左",,5.50000000000000000001,
~~~

~~~sh
moon run cmd/main -- --file examples/uv_vis.csv --rsd 5 --min-replicates 3 --curve-id UV-A --x-unit mg/L --y-unit Abs --format html --out uv-check.html
moon run cmd/main -- --file examples/edge_wls.csv --model wls --format csv --out rows.csv
moon run cmd/main -- --file examples/public/hg/hg_s2_wls.csv --model wls --format validation
moon run cmd/main -- --help
~~~

| 选项 | 行为 |
|---|---|
| `--file PATH`、`--file -`、`--text CSV_TEXT` | 文件、标准输入或文本。保留旧用法 `CSV_TEXT [百分比 [最少次数]]`。无参数为合成示例 |
| `--model ols` 或 `--model wls` | 四列或五列表头，顺序固定。三条以上标准、至少两个非负浓度水平、斜率非零 |
| `--rsd 10`、`--min-replicates 2` | 默认示例阈值。严格大于才超限。样本 SD 的分母为 n−1。零均值不报告 RSD |
| `--curve-id`、`--x-unit`、`--y-unit`、`--note` | 标识、单位和来源，标签不转换单位。相同样品 ID 可交错，区分大小写 |
| `--format json`、`csv`、`html` | 全批审计、逐观测表、离线图文报告。原始行和外推决策都保留 |
| `--format validation` | 单独输出整水平留出 JSON。只使用标准行，不进行样品分组 |
| `--out PATH` | 独占创建 UTF-8 文件。省略时写标准输出。输入或 I/O 错误退出码 2，复核标志不改变成功码 0 |

UTF-8 支持文件头 BOM、LF、CRLF、带逗号或换行的双引号字段及成对引号转义。单项数字最多 96 个字符，显式指数绝对值不超过 400。CLI 文件及标准输入上限 16 MiB，每条记录最多 8,192 个 UTF-16 代码单元，最多 100,000 条观测。网页采用更小上限。详见[输入与资源限制](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/CONTRACT.md)。

Wasm 为默认目标。Native 需要 C 编译器，Windows 使用带 SDK 的 MSVC x64 工具链。Node 文件入口要求 Node.js 22.13+。rc3 Wasm GC 支持文本 CLI 和库，文件读写请使用其余目标。JSON 文件可分块写出，完整审计数据仍驻留内存。原始 CSV、JSON 和 HTML 可能包含样品编号，分享前核对权限。

## 导入到 MoonBit

[独立消费者](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/downstream/README.md)演示 JCAMP-DX 读谱、光谱预处理、标曲拟合和两批质控。下列最小例可用已发布的 `moon add dariyaams-afk/qc@0.2.0`，亦用于本版安装复验。新接口需要 0.3.0，在注册表提供前使用仓库内的 `moon run examples/import_demo`、`moon run examples/inverse95` 或[候选包消费测试](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/README.md)。

将下面两段分别保存为独立工程的 `moon.pkg` 和 `main.mbt`，在该工程执行 `moon run .`。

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

完整入口见[核心 API](pkg.generated.mbti)和[报告 API](report/pkg.generated.mbti)。`Calibration::from_weighted_csv` 只接收标准行，`curve.audit_sample_csv` 接受四列样品文件。`curve.estimate` 接受原始响应字符串。类型化 Double 只能按最短十进制回读，无法恢复上游已丢失的位数。返回的数组应视为只读。

## 证据和边界

[验证矩阵与性能](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/VALIDATION.md)　[浏览器 E2E](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/web/e2e.cjs)　[高精度参考](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/independent.py)　[生态比较](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/ECOSYSTEM.md)　[来源与 AI 参与](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/PROVENANCE.md)　[版本记录](CHANGELOG.md)　[贡献指南](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/CONTRIBUTING.md)

~~~sh
moon check --target all --deny-warn
moon test --target all
moon test --target all --release
moon fmt --check
python3 verification/gate.py --clean
~~~

在干净 Git 检出中运行。加上 `--full` 前请按[浏览器说明](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/web/README.md)安装测试驱动并准备浏览器。完整检查还会下载三份固定摘要的公开依赖，独立安装和运行光谱工程。GitHub CI 与公网注册表应核对相应提交和版本。

输入数字的精确判界不能消除实验误差。请另行检查基质效应、工作区、纯误差与失拟。软件不自动剔除标准、不选择权重或线性区间，不提供 LOD/LOQ、医疗诊断或合规放行。软件按 [Apache-2.0](LICENSE) 发布，数据按各自来源许可使用。

## English

LabBatch-QC is an offline MoonBit library, CLI and browser workbench. Fit an intercept with OLS or explicit positive WLS weights, inspect residuals, invert decimal readings, audit replicate eligibility and validate by holding out whole concentration levels. Open `web/LabBatch-QC.html` locally, or run `moon build` followed by `python3 verification/case_study.py`. The published UV–Vis example shows why admitting more samples does not establish better accuracy. The SERS example uses known spikes only. See [verification](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/README.md) for independent numerical checks.
