# 0.3.0 验证矩阵与性能

以下是 2026-12-31 北京时间在本机运行的证据。远程状态只看[提交对应的 GitHub Actions](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml)和[注册表](https://mooncakes.io/docs/dariyaams-afk/qc)。本地回环服务只验证归档和消费路径。文末保留历史测量，不能据此认定其他提交的结果。

~~~sh
moon version --all
moon check --deny-warn
moon build
moon test
moon fmt --check
python3 verification/gate.py --clean --cases 16
~~~

完整复核另按[网页测试说明](../web/README.md)准备浏览器与锁定依赖，给上述脚本增加 `--full`。原工作簿参数和验证原理见[验证入口](../verification/README.md)。

## 本地记录

Windows 11 x64 10.0.26200，moonc v1.0.0-rc3+59b6157b9、moon / moonrun 0.1.20261218、MSVC x64、Node 24.19.0、Python 3.14.8。以 [45fb2a1](https://github.com/dariyaams-afk/LabBatch-QC/commit/45fb2a172666c1f4cf09fdb049e75ea8e42ce45d) 为兼容基线。

| 目标 | Debug | Release | 独立消费工程 Debug |
|---|---:|---:|---:|
| Wasm | 86/86 | 86/86 | 4/4 |
| Wasm GC | 86/86 | 86/86 | 4/4 |
| JS | 86/86 | 86/86 | 4/4 |
| Native | 86/86 | 86/86 | 4/4 |

同一套 86 项具名测试跨平台重放，含原有 51 项和新增 35 项。独立消费工程另有 4 项。下面的对照次数不加入这两个测试数。

| 验证面 | 核对内容 | 独立入口 |
|---|---|---|
| API 与基线 | 12 个原测试文件摘要、15 条既有公开签名、6 个可构造结构。两版 Native 对 5 个示例和 128 个随机 OLS 输入的 266 份 JSON/CSV 字节一致 | [compatibility.py](../verification/compatibility.py) |
| OLS 和 WLS | 首轮全流程每种构建各 12 个固定种子随机批次，另测定向反例与公开数据。数值容差 1 ULP，观测最大 0 ULP。区间位置和标志逐项相等 | [verify.py](../verification/verify.py)、[weighted.py](../verification/weighted.py)、[independent.py](../verification/independent.py) |
| 留出与区间 | 24 个随机输入及 4 个公开数据模型合计 178 次逐折暴力重拟合，每个后端和模式重放。区间另以有理数检查方向、相邻浮点和不可计算原因。t 表逐项核对 | [levels.py](../verification/levels.py)、[intervals.py](../verification/intervals.py)、[分布与模拟](INTERVAL.md) |
| UV–Vis | 60 组原表数值对照，2 批各 18 条标准读数、3 条未加标测定、9 条加标测定。4 个模型运行共 24 次按水平重拟合 | [原表与误差](../examples/public/hg/README.md) |
| SERS | 原始 105 条积分重算，按基底平均为 21 个已知标准。Decimal 与公开表最大绝对差约 1.15×10⁻¹¹。独立 MoonBit 消费工程约 5.46×10⁻¹² | [原始窗口](../examples/public/sers/README.md)、[独立消费脚本](../verification/downstream.py) |
| 可复核输出 | 10 个内置批次各 3 份常规报告，共 30 份，另检验 SVG 坐标与 43/46 列。Chrome 实测断网及本地子路径，分别对 46 个实际下载文件复核 Wasm CLI 字节 | [examples.py](../verification/examples.py)、[e2e.cjs](../web/e2e.cjs) |
| 故障注入 | 检出 24/24 个有针对性的变异，编译异常或进程崩溃不能算断言。前后未注入套件均通过 | [mutations.py](../verification/mutations.py) |
| 资源与诊断 | Wasm、Native、Node 三个文件入口实测 16 MiB、超出一字节、行数、恶意文本、非法 UTF-8、管道、保留现有文件及精确通分上限 | [resources.py](../verification/resources.py) |
| 源码包 | 连续两次打包 SHA-256 相同。逐项核对 66 个归档文件、真实临时注册表安装、README 提取编译与四模块消费 | [package_check.py](../verification/package_check.py)、[独立工程](../downstream/README.md) |

### 让错误确实发生

在临时副本把十进制工作区比较改成直接比较 Double，编译并输入 [edge_wls.csv](../examples/edge_wls.csv)。错误版本将六条全部计入。恢复整数比较后，只计入第 6、7、8、9 行。第 5 和 10 行分别位于下界外和上界外。这个反例是人为引入的缺陷，不归咎于 0.2.0。真实 0.1.0 端点误判另有[早期 CLI 输出](../tests/regression/baseline_0a27564.json)。保留故障版与还原版的实际 JSON 及各次完整断言日志可运行

~~~sh
python3 verification/mutations.py --logs _build/fault-evidence
~~~

### 覆盖量为什么有几个数字

在根目录运行 `moon coverage clean`、`moon test --enable-coverage`、`moon coverage analyze -- -f cobertura -o _build/coverage.xml`。默认 Wasm 的 Cobertura 报告给出 **963 / 1053 个可插桩行，91.45%**。同一记录的 `full_summary` 为 1291 / 1410 个插桩位置，`moon coverage analyze` 的文本视图列出 12 个文件的 55 个未覆盖行提示。三种输出的计数单位与定位方法不同，不能相减或加总。

* 进程入口、文件系统与退出码由外部 CLI、浏览器及安装检查执行，默认单测插桩不会合并其他进程的命中。JS 独有桥接层、Wasm GC 文件错误分支和独立模块同样不在上述覆盖分母里。
* 极端输入的文件长度、超行数等由 [resources.py](../verification/resources.py) 从进程外验证。数值解析的防御分支、不可达的正宽度不变量、诊断展示和极端 MAE 通分失败仍有未覆盖情况。没有声称全路径可达或完备证明。

## Native Release 端到端实测

~~~sh
moon build --target native --release
python3 verification/benchmark.py --baseline /path/to/0.2.0/main --repeats 7
~~~

[基准脚本](../verification/benchmark.py)生成三个标准点和每组五条交错的合成样品。每种模式先核对完整输出，再轮换顺序启动七个新进程。包含启动、读 CSV、校准、分组、序列化、实际创建普通 JSON 文件与退出，不含编译、数据生成及父进程读回校验。时间取中位数，内存取七次 OS 高水位的最大值。Windows 使用 PeakWorkingSetSize，MiB=2²⁰ 字节。WLS 的相对权重是 1、4、2，拟合的是同一完美直线；这是端到端导出成本实验，不反映任意复杂标曲的性能。

| 样品行 | 0.2.0 OLS，ms / MiB | 0.3.0 OLS，ms / MiB | 0.3.0 WLS，ms / MiB |
|---:|---:|---:|---:|
| 100 | 30.88 / 8.73 | 32.06 / 8.77 | 34.63 / 8.81 |
| 1,000 | 62.00 / 12.63 | 61.35 / 8.91 | 61.30 / 8.93 |
| 10,000 | 440.72 / 56.32 | 332.29 / 16.37 | 335.60 / 16.37 |
| 50,000 | 2074.75 / 247.29 | 1637.87 / 49.22 | 1651.95 / 49.38 |

5 万样品行、1 万个交错组。两个 OLS 输出均为 19,788,204 字节，SHA-256 均为 `7cd79052b361ac312dba17060ef7b5288748101d44219c55af8fccc49c748efa`。在此平台，分块序列化后的 OLS 进程峰值降低约 80%。小批次的时间差可能由进程启动、磁盘与系统负载主导，不声称全面提速。分块只减少额外 JSON 对象树，输入和审计仍在内存中。不能把这些数字当作网页或标准输出性能，也不与下方旧版写入空设备的记录比较。

---

# 历史记录 · 0.2.0 开发期的 420c9b9

下文来自当时的开发快照，用于保留原有记录。版本、测试数量、路径行为和性能口径以当时提交为准。

## 实测代码快照

2026-12-30 在 Windows 11 Pro for Workstations 10.0.26200、AMD Ryzen 9 8945HX（16 核 32 线程）、约 31.2 GiB 可见内存上完成。基准提交 [420c9b9](https://github.com/dariyaams-afk/LabBatch-QC/commit/420c9b9965e4c55431467e5f01c6671521fddd24) 固定了数值实现、报告和本次故障注入脚本。下列计数对应这个提交。后续提交的实际结果可从 [CI 运行记录](https://github.com/dariyaams-afk/LabBatch-QC/actions/workflows/ci.yml)或新检出日志查看。

* moon 0.1.20261218 (6ec65ea)，moonc v1.0.0-rc3+59b6157b9 (2026-12-22)，moonrun 0.1.20261218。
* Native 使用 MSVC x64 19.44.35230 与 Windows SDK 10.0.26100.0。先前尝试中系统缺 C 编译器，内置 TinyCC 缺 Windows 头文件，GCC 触发 rc3 仅支持 MSVC 的运行时检查。最终使用独立目录的微软工具与 SDK，并重新运行全部目标。没有修改运行时源文件。
* Node.js 24.19.0，Python 3.14.8。干净 Git 克隆，运行前后 `git status --porcelain` 均为空。源码包连续构建两次的摘要相同，临时回环服务下的 `moon add` 及调用通过。此记录只证明本机验证，没有以本地结果替代 GitHub Actions 或公网 Mooncakes 回执。

~~~sh
moon version --all
moon check --deny-warn
moon build
moon test
moon fmt
moon info
git diff --exit-code
python3 verification/gate.py --clean --cases 96 --dai /path/to/original.docx --norris /path/to/Norris.dat
~~~

最后两个参数指定[原数据](../verification/README.md)，可以单独省略。省略时仍运行内置的公开数据转录和逐点留出，跳过相应文件的外部复验。完整验证脚本逐条打印命令、提交号、原始测试摘要、例子、对照误差、生成物和安装结果。Windows 可使用 py。

| 目标 | 调试版 | 发布版 | 各模式对照批次 | 各模式数值或缺值核对 |
|---|---:|---:|---:|---:|
| Wasm | 46/46 | 46/46 | 110 | 13,696 |
| Wasm GC | 46/46 | 46/46 | 110 | 13,696 |
| JS | 46/46 | 46/46 | 110 | 13,696 |
| Native | 46/46 | 46/46 | 110 | 13,696 |

每个目标两种模式各 0 项失败。相同的 46 项断言用例在不同目标上重复运行。原始摘要为 `Total tests: 46, passed: 46, failed: 0.`。独立有理数与 Decimal 参考转换到 binary64 后，所测最大差异 0 ULP，允许 1 ULP。包含 96 个种子固定的随机批次、7 个固定输入、6 个逐点留出和 1 个外部参考批次。报告文件另有 12 份重建、309 项数值或缺值对照，并逐个检查 SVG 坐标、CSV 行和质量标志。

`moon coverage analyze` 在该快照报告 10 个文件的 51 条未覆盖行，其中 26 条在命令行或示例入口。进程外的 CLI 和安装调用不会自动计入单元测试插桩。仍有防御性错误路径与展示分支未覆盖，不声称 100% 覆盖。

## 独立参考与误差

[NIST Norris](https://www.itl.nist.gov/div898/strd/lls/data/Norris.shtml) 的 36 个臭氧监测仪校准观测。原始文件 SHA-256、分隔和映射在 [public_data.py](../verification/public_data.py) 中固定。原表未声明 x、y 的具体物理单位。下表使用 NIST 公开舍入值，按相对误差 ≤ 10⁻¹⁴ 核对。

| 项目 | MoonBit | NIST | 绝对差 |
|---|---:|---:|---:|
| 截距 | −0.26232307377402947 | −0.262323073774029 | 4.44×10⁻¹⁶ |
| 斜率 | 1.0021168180204545 | 1.00211681802045 | 4.44×10⁻¹⁵ |
| R² | 0.9999937458837117 | 0.999993745883712 | 3.33×10⁻¹⁶ |
| SSE | 26.61739852942236 | 26.6173985294224 | 3.91×10⁻¹⁴ |
| 残差 SD | 0.88479639614437255 | 0.884796396144373 | 4.44×10⁻¹⁶ |

[Dai 2026 原始表](https://doi.org/10.17632/6wyth849b8.1) 与本项目[转录数据](../examples/public/pb570.csv)的六行逐项一致。完整直线斜率 0.07145714285714286，截距 0.032857142857142856，R² 0.9992357564996242。将一个标样当作未知、用剩余五个拟合，六次分别得到下表。

| 留出浓度（mg/L） | 反算值（mg/L） | 相对剩余标准点 |
|---:|---:|---|
| 0 | −0.0849858356941 | 下界外 |
| 1 | 1.01360030223 | 内插 |
| 2 | 2.03803641092 | 内插 |
| 3 | 2.99609502115 | 内插 |
| 4 | 4.10648854962 | 内插 |
| 5 | 4.85205479452 | 上界外 |

四个内插点的平均绝对误差为 0.0405075604046 mg/L。两次外推均保留，但没有混入该内插误差。六点没有同水平复测，不能据此给出纯误差 F 检验。结果仅描述这一份数据和当前检验方式。

## 回归为何有用

[原始 CLI 快照](../tests/regression/baseline_0a27564.json)有 1/2 个有效端点。加入正、负斜率和邻近端点三项回归后，旧实现结果为 12 项中 11 通过、1 失败。修复后 `0.1`、`0.3` 均进入统计，`0.099`、`0.301` 仅供追溯。

[故障注入脚本](../verification/mutations.py)逐次在临时副本中引入十种错误。包括丢掉下端点、用浮点判断代替精确判号、反转斜率方向、总体 SD 替代样本 SD、阈值相等误判、计入无效样、删除无效行、反转残差、纯误差自由度错误及舍入中点规则错误。10/10 被真实失败断言捕获。编译失败不计为成功检测。变更前后原套件均通过。结果只涵盖选定的十类错误。

## 本机端到端耗时

运行 `moon build --target native --release` 后执行 `python3 verification/benchmark.py`。3 个标准点，加下表的合成样品行，每个 ID 交错出现 5 次。先验证输出行数、分组与有效数，再预热一次。每个规模独立启动 7 个进程，包含启动、读文件、拟合、反算、汇总、生成 JSON 和写入空设备，排除写入普通磁盘的成本。未比较其他项目，不外推到别的机器。

| 样品行 | 组数 | CSV 字节 | JSON 标准输出字节 | 7 次中位数（ms） | 最小–最大（ms） |
|---:|---:|---:|---:|---:|---:|
| 100 | 20 | 1,832 | 38,939 | 11.288 | 10.399–23.063 |
| 1,000 | 200 | 18,532 | 384,199 | 24.364 | 22.266–27.425 |
| 10,000 | 2,000 | 194,532 | 3,909,103 | 146.035 | 143.169–150.262 |
| 50,000 | 10,000 | 994,532 | 19,788,197 | 807.609 | 778.192–847.376 |

批次和报告均驻留内存，数据跨度越大，精确整数位数可能越多。该实验没有给出峰值内存、最大可接受文件大小或吞吐量保证。
