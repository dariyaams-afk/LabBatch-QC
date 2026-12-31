# 如何从一次读数复核到模型

~~~mermaid
flowchart LR
  A["标准与样品 CSV"] --> P["UTF-8、字段、原行和十进制"]
  B["测量软件 / 下游光谱工程"] --> T["Observation 或原始十进制"]
  P --> F["OLS / 显式 WLS 标曲"]
  T --> F
  F --> M["Calibration 私有整数模型"]
  M --> D["残差、纯误差、失拟"]
  M --> L["整水平留出"]
  M --> I["可选单次反算区间"]
  M --> J["反算与精确范围判号"]
  P --> J
  J --> Q["有效复测的 SD 与 RSD"]
  J --> U["逐条决策和排除原因"]
  Q --> R["Audit"]
  D --> R
  U --> R
  R --> O["JSON / CSV / SVG + HTML"]
  O --> C["CLI"]
  O --> W["浏览器 Worker"]
  L --> C
  L --> W
~~~

## 入口和责任

| 层 | 主要文件 | 保留的信息 |
|---|---|---|
| 原始记录 | [csv.mbt](../csv.mbt)、[numbers.mbt](../numbers.mbt) | 物理起止行、原文、字段值、按十进制整数缩放的值。文件只读，坏批次不写出统计 |
| 建模 | [calibration.mbt](../calibration.mbt)、[weighted.mbt](../weighted.mbt)、[curve.mbt](../curve.mbt) | 可复用私有标曲保留标准和精确系数，公开 Fit 用于显示。标准与样品 CSV 可分开 |
| 适用性 | [diagnostics.mbt](../diagnostics.mbt)、[validation.mbt](../validation.mbt) | 失拟自由度、每个移去浓度的全部行、剩余范围、预测误差、不可计算原因 |
| 推断 | [interval.mbt](../interval.mbt) | 调用者显式指定误差模型。只接受单个未知浓度的一组读数，条件不足返回错误 |
| 质量控制 | [trace.mbt](../trace.mbt)、[qc.mbt](../qc.mbt)、[replicates.mbt](../replicates.mbt) | 同一决策同时驱动有效数、样本 SD、RSD 和原因说明。恒定顺序，不改原始响应 |
| 呈现 | [report](../report)、[cmd/main](../cmd/main)、[cmd/web](../cmd/web) | 标曲与残差 SVG、逐行表、结构化 JSON。Node 适配文件，浏览器负责界面和任务管理 |
| 验证 | [verification](../verification)、[downstream](../downstream) | 公开数据逐格比对、独立数学公式、实际导出、故障注入、真实编译后的外部消费 |

## 一次决定如何跨系统复核

[测定液 S2+3](../examples/public/hg/hg_s2.csv) 的 CSV 第 29 行对应 Raw S2!E11 和 SMPL 2!C28。原始响应为 0.536。原表的加标标签存在疑点，保留来源供核查。在 OLS 模型上，十进制逆算超过 5 mg/L；决策附带 `above_range` 和 `exact_extrapolation`，`used` 缺省。有效数为零，报告不伪造均值。选择公开 WLS 文件后重新拟合，原始响应不变。点击「OLS / WLS 留出对照」核对模型选择带来的误差变化。

![按测定追溯](images/trace.png)

## 资源和分发

核心模块只使用标准库。批次记录与审计结构驻留内存，文件 JSON 用 [json_chunks](../report/json.mbt) 逐片编码数组并顺序写出。每片最多 256 个数组元素，解析、拟合和质控在创建目标文件前完成。磁盘写入中断仍可能产生未完成的文件，程序不承诺跨文件系统的事务写入。HTML、CSV、标准输出和浏览器导出仍构造完整字符串。

浏览器单页将已编译的同一模块和公开示例嵌入 HTML。工作线程除传参和消息传递外不实现第二套算法。页面不访问外部网络。检出源码可以离线构建，开发者的验证依赖和两个真实数据摘录不进入 Mooncakes 源码包。公开分发材料与编译器缓存、个人数据、测量文件分开管理。
