# 接口和报告字段

每批一条标曲。CSV 标准点与样品可交错。标曲标识默认 C1，建议用项目内唯一的批次标识。程序不根据文件名推断单位、仪器或实验条件。多标曲文件请先按方法分开，避免混合拟合。

## 输入与资源限制

默认 OLS 表头 `kind,id,concentration,response`。显式 WLS 使用 `kind,id,concentration,response,weight`。两条入口均不自动猜测列和模型。标准浓度非负，样品浓度留空。WLS 要求每条标准行的末列为正十进制权重，样品末列为空。给未知样填写权重、小数点逗号、混入千分位或丢失末尾空列都会报错。测量响应和浓度必须同时可表示为有限 Double，不能用空值代替 0。

| 对象 | 上限 | 响应 |
|---|---:|---|
| CLI 文件与标准输入、`decode_csv` | 16 MiB | 分块读取文件和管道，超过即拒绝。调用 `decode_csv` 时字节已由调用者提供 |
| CSV 字符串 | 16,777,216 个 UTF-16 代码单元 | 按字符串长度检查，与多字节 UTF-8 长度不同 |
| 单条记录、观测数 | 8,192 个代码单元、100,000 条 | 计入跨行引号字段，错误含起始物理行 |
| 十进制字段 | 96 字符，显式指数绝对值 ≤400 | 数字在去两侧空白后检查。阈值还必须能经 Double 最短十进制无损回读 |
| 曲线标识、单个单位、备注 | 128、64、512 个代码单元 | 限制报告中重复元数据的放大 |
| 网页 | 1 MiB、5,000 个换行分段、8 个本地批次 | 上限与 30 秒线程超时属于浏览器入口，见[网页说明](../web/README.md) |

这些限制是防御性上界，不保证达到上界时的性能。类型化数组由调用方控制，接口仍会全批保留审计信息。诊断和留出误差的通分位数单独设限。合法输入不等同于方法合格。

## 从输入到结果

| 层 | 调用 | 保证 |
|---|---|---|
| 输入 | `decode_csv`、`parse_records`、`parse_csv` | UTF‑8 检查并定位物理行。parse_records 可单独检查原始记录，无需拟合 |
| 校准 | `fit`、`Calibration::from_csv`、`Calibration::from_standards` | fit 从混合行中取标准。两个构造函数拒绝样品行，保留非公开精确模型 |
| 反算 | `curve.estimate(response, id=..., row=...)` | 以十进制字符串接收一个响应，返回直接值和决策。浓度位置按 x 轴方向定义 |
| 复测 | `audit_csv`、`audit`、`curve.audit_samples` | 返回包含报告和证据的 Audit。每次调用独立分组。复用标曲时标准来源与新测定来源可不同 |
| 兼容 | `run_csv`、`analyze` | 返回原 Report，不附扩展审计记录。旧结构保留可构造性 |
| 导出 | `@json.to_json(audit).stringify()`、`@report.csv(audit)`、`@report.html(audit)` | 单次分析可导出三种格式，无重复拟合。报告函数接收未被调用者改动的 Audit |

[核心声明](../pkg.generated.mbti) · [导出声明](../report/pkg.generated.mbti) · [独立调用示例](../examples/import_demo) · [复用标曲测试](../curve_test.mbt)

### 把有效复测追溯到原行

打开[平行样 JSON](../examples/reports/parallel_qc.json)。在 `quality` 找到 `C,复测`。该组总共三条，有效两条。原 CSV 第 10、13、17 行的响应依次为 5.2、9、5。第 13 行直接反算为 4，超过标曲上限 3，`used` 缺失但 `estimate` 仍为 4。均值来自 2.1 与 2.0，因此为 2.05。最低要求为 3 次有效测定，需复核这个缺口。

### 0.3.0 新接口

| 调用 | 输入与输出 |
|---|---|
| `audit_weighted_csv` | 五列混合批次 → Audit。必填参数顺序和元数据与 `audit_csv` 一致 |
| `Calibration::from_weighted_csv` | 五列且只含标准。所有权重均在拟合前验证 |
| `Calibration::from_weighted_standards` | 类型化标准数组和等长的十进制权重字符串数组，按位置对应，不按 ID 合并 |
| `curve.audit_sample_csv` | 四列且只含样品。复用 OLS 或 WLS 标曲。`csv_standards_csv_samples` 或 `double_standards_csv_samples` 描述两份来源，行号按文件分别计算 |
| `curve.validate_levels()`、`validate_levels_csv` | 逐水平留出。后者用 `weighted=true` 读取五列。默认忽略样品对拟合的贡献，仍检查其输入格式 |
| `curve.inverse_interval95` | 需明确 `noise`，返回区间或具体原因。见[区间约定](INTERVAL.md) |
| `@report.json_chunks` | 惰性单次迭代。按顺序无分隔拼接与完整 JSON 一致，不能将每片当作独立 JSON |

`--format validation` 只产生验证对象。`curve_id` 和 `model` 标识输入，`folds` 按浓度首次出现排序。每折保存移去的 `rows`、是否原端点 `endpoint`、剩余 `fit`、被移去行的 `readings` 和 `mae`。逐次 `error` 为反算减已知值。`interior_n` 是所有内部已知行的数量，`interior_extrapolations` 是已计算的内部折中反算越界的行数。`interior_mae` 以全部内部行数作分母，含越界预测。没有内部水平、内部折不可算、分母过大、结果不可表示时用 `unavailable` 给出原因。核对格址、单位、权重、原始读数或 QC 阈值时请同时保存同批次常规审计报告，验证对象不重复这些内容。

### JSON 版本

OLS 保持 `schema_version=0.2.0`。WLS 输出 `0.3.0`，增加 `trace.weighting`。其中 `model=wls`，`weights` 按 `standards` 顺序保留去外围空白后的十进制字符串，`normalization=mean_one` 说明诊断量的尺度。原文见 `raw_record`。标准权重不用于平行样统计。

| 区域 | 字段与语义 |
|---|---|
| 顶层 | schema_version 为输出模式版本。rsd_limit_percent 和 min_replicates 保留实际使用的设置 |
| fit | n 为全部标准行数，slope、intercept 为拟合系数，r2 为决定系数，min_x 与 max_x 为闭区间浓度边界 |
| standards | 每条含 row、id、concentration、observed、predicted、residual。残差为实测减拟合 |
| samples | 每条含 row、sample_id、response、concentration、valid、flag。concentration 为直接浮点公式值，不能凭它的正负判断是否有效 |
| quality | 每组含 sample_id、n_total、n_valid、mean、sd、rsd_percent 与有序 flags |
| trace | curve_id、x_unit、y_unit、note 以及 basis。csv_decimal 表示读取原始十进制，double_roundtrip_decimal 表示调用方已给 Double，csv_standards_double_samples 表示复用 CSV 标曲并输入类型化样品 |
| trace.records | 文件顺序的 observation、end_row、raw_record。observation.row 为记录起始物理行。跨行 ID 规范化为 LF，原始记录保留内嵌 CRLF。跳过空白行，不保存表头和记录间换行符。typed 数据无 raw_record |
| trace.decisions | 与 samples 同序，同 row，带 curve_id。position 为 below_range、lower_endpoint、interior、upper_endpoint、above_range。estimate 是精确反算的可表示值。used 仅纳入统计时存在。classification_changed 指直接浮点落区与精确判定是否不同 |
| trace.diagnostics | levels、sse、residual_sd、pure_error_ss、lack_of_fit_ss、df_pure_error、df_lack_of_fit、lack_of_fit_f、flags |

缺失可选项由 JSON 省略、CSV 留空、HTML 显示 —。缺失值与观测零不能互换。数组以原行或首次出现的样品为顺序。程序化读数的 row 由调用方提供，若分文件使用可能重号，判断时同时核对来源、记录种类和数组位置。

### 标志词典

| 字段 | 标志 | 含义 |
|---|---|---|
| samples.flag | ok | 有效，按精确式纳入 |
| samples.flag | out_of_range | 真实外推，原值保留，统计排除 |
| samples.flag | non_finite / numeric_underflow | 直接反算无法表示或区间内非零逆算过小，排除并复核 |
| decisions.reason | in_range / rounded_inverse | 直接反算与精确式一致，或两者在显示精度上不同但落区不变 |
| decisions.reason | roundoff_recovered | 原始浮点判断越界，精确判号恢复为有效 |
| decisions.reason | exact_extrapolation | 精确判号越界，即使直接反算显示为端点也必须排除 |
| decisions.reason | non_finite / numeric_underflow | 同相应的 samples.flag |
| quality.flags | invalid_replicates | 有测定未纳入。其余有效测定仍用于统计 |
| quality.flags | insufficient_replicates | 有效次数低于设置 |
| quality.flags | rsd_above_limit | 精确平方比较超过 RSD 阈值 |
| quality.flags | undefined_rsd | 至少两次有效测定，均值为零 |
| quality.flags | numeric_range_error | 至少一个组统计量不能由 Double 有效表达 |
| diagnostics.flags | only_two_levels / no_replicated_levels / zero_pure_error | 缺失失拟自由度、缺失纯误差自由度、或纯误差为零。不计算 F |
| diagnostics.flags | diagnostic_range_error | 至少一个诊断量不可表示，其他可用量继续报告 |
| diagnostics.flags | diagnostic_denominator_limit | 分解通分超过 16,384 位，保留总量，拒绝给出不完整的纯误差、失拟或 F |

### CSV 和 HTML

OLS CSV 有 43 列。WLS 追加 `model`、`weight`、`weight_normalization` 三列，样品权重列为空。每条观测占一条记录，样品行重复该组的汇总，标准行附带预测和残差。每行有模型信息、阈值和原记录。多标志用竖线分隔。文本里的双引号按 CSV 规则加倍。潜在表格公式前缀用单引号保守保护，避免直接执行公式。导入电子表格时将标识列按文本处理，并保留 JSON 与源 CSV。

HTML 内嵌 SVG，完全离线。图的横轴为浓度，纵轴为响应或残差，按标准实测值和拟合端点定轴。完全重合的标准点可能覆盖，需核对标准表。残差全为零时图上只标零线。图示与汇总通常约六位有效数字，悬停看精度。HTML 不包含外部脚本。严禁把不属于同一标曲的批次合并后解读。
