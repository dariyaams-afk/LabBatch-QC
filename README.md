# LabBatch-QC

[![GitHub Actions](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml)　[Mooncakes 0.3.0](https://mooncakes.io/docs/dariyaams-afk/qc@0.3.0)　[Apache-2.0](LICENSE)　[English](#english)

**三条读数相当接近，为什么一条也不能计入？** LabBatch-QC 用 MoonBit 拟合标准曲线，反算未知样浓度，检查平行测定，并把每条读数、计入理由和原始行写入同一份报告。

**[一键复现真实 UV–Vis 案例](https://dariyaams-afk.github.io/LabBatch-QC/)**　**[90 秒实机演示 · MP4](https://github.com/dariyaams-afk/LabBatch-QC/releases/download/v0.3.0/LabBatch-QC-0.3.0-demo-zh.mp4)**　[中文字幕](https://github.com/dariyaams-afk/LabBatch-QC/releases/download/v0.3.0/LabBatch-QC-0.3.0-demo-zh.srt)　[离线单页](https://github.com/dariyaams-afk/LabBatch-QC/raw/refs/heads/main/web/LabBatch-QC.html)　[版本与验证](https://github.com/dariyaams-afk/LabBatch-QC/releases/tag/v0.3.0)

打开复核台即可在浏览器本机计算。点 **S2+3** 追溯三个原始读数，再点 **OLS / WLS 留出对照**。无需安装，不上传实验数据。网页与 CLI 共用 MoonBit 计算核心与导出器，离线使用请保存 HTML 后双击。

| 技术贡献 | 可直接核对的结果 |
|---|---|
| [十进制精确判界](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/NUMERICS.md) | 在「加权标曲判界」合成反例中，三条响应的浮点显示值均为 1.5。保留输入十进制的 BigInt 判号将它们分别识别为界外、下端点和界内。 |
| [OLS / WLS 真实反例](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/hg/README.md) | S2 加标 3 mg/L 后，计入数从 0/3 变为 3/3，整水平留出内部 MAE 却由 0.188 升至 0.259 mg/L。S1 的 MAE 则由 0.153 降至 0.132 mg/L。 |
| [SERS 跨批复算](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/sers/README.md) | 三批水样已知加标。105 个空间测点先按每个基底五点取平均，保留 21 个基底与样品瓶实验单位。整批留出的响应 RMSE 从直接浓度轴的 3304.74 降至对数浓度轴的 1009.81，仅适用于该数据。 |

**解读限制**　[Fadhilah 等的原始工作簿](https://doi.org/10.17632/b2g644nf5z.1)中，Raw S2 的加标标签写作 s1。九个数值与 SMPL 2 对应，按后者分组并保留标签疑点。跨批估计的权重仅作敏感性分析，失拟需要复核，不能据此确认未知样真值。本例从 [Lee 等的 SERS 数据](https://doi.org/10.17632/fdkcn5m5fh.1) 中只取已知加标标准，不把空间测点当独立样品。两组公开数据按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 摘录、重排、复算并绘图。

![复核台中的整水平留出对照](https://raw.githubusercontent.com/dariyaams-afk/LabBatch-QC/main/docs/images/holdout.png)

[演示脚本与答辩](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/docs/DEMO.md)　[构建与 Pages 部署](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/web/README.md)　[独立光谱工程](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/downstream/README.md)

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

在独立工程中运行下面的命令。四列 OLS 调用继续兼容 [0.2.0](https://mooncakes.io/docs/dariyaams-afk/qc@0.2.0)，加权与整水平验证使用 [0.3.0](https://mooncakes.io/docs/dariyaams-afk/qc@0.3.0)。

~~~sh
moon add dariyaams-afk/qc@0.3.0
~~~

[独立消费者](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/downstream/README.md)演示 JCAMP-DX 读谱、光谱预处理、标曲拟合和两批质控。仓库内可运行 `moon run examples/import_demo` 或 `moon run examples/inverse95`。若要逐文件复核已发布包，请从 [v0.3.0 对应源码](https://github.com/dariyaams-afk/LabBatch-QC/tree/v0.3.0) 执行[公网消费核对](https://github.com/dariyaams-afk/LabBatch-QC/blob/v0.3.0/verification/README.md)。本首页的展示链接在发版后单独更新。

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

LabBatch-QC is an offline MoonBit library, CLI and browser workbench. Fit an intercept with OLS or explicit positive WLS weights, inspect residuals, invert decimal readings, audit replicate eligibility and validate by holding out whole concentration levels. [Run the public example](https://dariyaams-afk.github.io/LabBatch-QC/), [download the 90-second demo](https://github.com/dariyaams-afk/LabBatch-QC/releases/download/v0.3.0/LabBatch-QC-0.3.0-demo-zh.mp4), open `web/LabBatch-QC.html` locally, or run `moon build` followed by `python3 verification/case_study.py`. The published UV–Vis example shows why admitting more samples does not establish better accuracy. The SERS example uses known spikes only. See [verification](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/verification/README.md) for independent numerical checks.
