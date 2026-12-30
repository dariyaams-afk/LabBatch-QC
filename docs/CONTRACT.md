# 接口和报告字段

每批一条标曲。CSV 标准点与样品可交错。标曲标识默认 C1，建议用项目内唯一的批次标识。程序不根据文件名推断单位、仪器或实验条件。多标曲文件请先按方法分开，避免混合拟合。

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

### JSON 0.2.0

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

### CSV 和 HTML

CSV 把 43 列按每个观测展开，样品行重复该组的汇总，标准行附带预测和残差。每行有模型信息、阈值和原记录。多标志用竖线分隔。文本里的双引号按 CSV 规则加倍。潜在表格公式前缀用单引号保守保护，避免直接执行公式。导入电子表格时将标识列按文本处理，并保留 JSON 与源 CSV。

HTML 内嵌 SVG，完全离线。图的横轴为浓度，纵轴为响应或残差，按标准实测值和拟合端点定轴。完全重合的标准点可能覆盖，需核对标准表。残差全为零时图上只标零线。图示与汇总通常约六位有效数字，悬停看精度。HTML 不包含外部脚本。严禁把不属于同一标曲的批次合并后解读。
