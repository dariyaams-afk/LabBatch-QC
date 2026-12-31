# 与 MoonBit 相邻工具的关系

2026-12-30 检索 [Mooncakes 公开目录](https://mooncakes.io/api/v0/modules)，当次返回 5,060 条模块记录，目录文件 SHA-256 为 `a22c5cf8a2804d75f80a47d34d2296f60753b9e843ce73bea5a587ff992e9e6cb`。检索名称、描述和关键词，覆盖 calibration、spectroscopy、quality control、laboratory、linear regression、CSV、标准曲线、申报书所列四包。进一步查看下列版本公开分发包的接口或说明。此处比较可复用的工作方式，不对功能完备程度、速度或准确性作排名。未列出的包可能也有相似能力。

| 公开模块 | 核对的能力 | 本项目需要补足的那一步 |
|---|---|---|
| [justjavac/csv 0.1.0](https://mooncakes.io/docs/justjavac/csv@0.1.0) | parse、find_separators，面向字节的 CSV 解析 | 标准行和样品行有不同的浓度约束，还要保留原始十进制字段和跨行来源 |
| [clhhhhh/moon-csv-lite 0.1.0](https://mooncakes.io/docs/clhhhhh/moon-csv-lite@0.1.0) | 表级合同、方言、质量审计和预览 | 在表结构合格后，用一条拟合标曲确定每次测定是否可计入 |
| [hxiuzheng/robust_stats 0.2.2](https://mooncakes.io/docs/hxiuzheng/robust_stats@0.2.2) | linear_regression、weighted_linear_regression、coefficient_of_variation、huber_regression、回归诊断和流式统计 | 将反算、严格的十进制落区与组内有效数绑定，保留无法统计的行 |
| [Qjoy127/moonspectralprep 0.3.5](https://mooncakes.io/docs/Qjoy127/moonspectralprep@0.3.5) | 光谱预处理、散射校正、局部多项式、重采样 | 输入一个已定义的仪器响应，按标曲和批次复核浓度。项目不自行选峰 |
| [zbhzs1/moonjcamp 0.4.0](https://mooncakes.io/docs/zbhzs1/moonjcamp@0.4.0) | JCAMP-DX、谱图交换及检查 | 从经研究者确认的标量响应开始，保留一次测定到质量汇总的关联 |
| [DDD12345-D/retest-audit 0.1.10](https://mooncakes.io/docs/DDD12345-D/retest-audit@0.1.10) | 比较复测记录转录与参考数据 | 在测定数据本身上拟合、反算、筛选与统计。转录核验仍可由独立工具完成 |
| [impart563/clinical-lab-qc 0.2.0](https://mooncakes.io/docs/impart563/clinical-lab-qc@0.2.0) | 自定义内控规则、回放与多格式审计 | 处理化学标曲的浓度区间与平行样，未实现临床规则或患者结果放行 |

## 可执行的区别

1. [同一 Double，两种判定](../csv_test.mbt)。0.099999999999999999999 与 0.1 舍入到同一浮点数。原始十进制响应和标曲整数差提供区分依据。
2. [两条不同数据路径](../curve_test.mbt)。先拟合一次，再导入不同批次的样品，验证模型不变、前一批次的 ID 及阈值不进入后一批。
3. [带复测的负斜率](../examples/reports/fluorescence.json)。原始标准点、纯误差、失拟、外推原因与样品组同时可核对。
4. [跨格式核对](../verification/examples.py)。独立解析 HTML 中的 SVG 坐标和 CSV 的 43 列，与同一份 JSON、原始输入及独立参考比较。
5. [真实外部数据](../verification/README.md)。使用有来源与条件说明的吸光度表和 NIST 参考数值。未声称已被实验室采用、优于其他库或为生态首个实现。

## 0.3.0 的实际组合

独立模块 [example/spectrum_qc](../downstream/README.md) 与本模块分离。下表以公开分发包中的接口及实际编译调用为依据。`robust_stats` 已有 WLS，新增价值是校准反算与批次决策的联动。下面的 SHA-256 是复验时下载的原始 ZIP 摘要，脚本会先验证再安装。依赖只供独立示例使用，不打入 qc 源码包。

| 模块及许可 | 实际调用 | 分发 ZIP 的 SHA-256 |
|---|---|---|
| [moonjcamp 0.4.0](https://github.com/zbhzs1/moonjcamp)，MIT | `read_spectra` 解析合成红外 JCAMP-DX，拒绝缺点和单位不符 | `c02c24db7b119cb7cc42fff3be61a780f630a26011ce4bfacdd5b4f4557a1519` |
| [moonspectralprep 0.3.5](https://github.com/Qjoy127/moonspectralprep)，MIT | `spectrum`、`mean`、`subtract_baseline`、`integrate_band` 计算真实 SERS 积分与合成弦基线面积 | `24720354462a6126cfc995567d2dfaf39623825bc94d4fccc60c1fbc3e1fd7e1` |
| [robust_stats 0.2.2](https://github.com/hxiuzheng/moon-robust-stats)，Apache-2.0 | `weighted_linear_regression` 独立比较可精确表达的合成系数，斜率 2，截距 1.5 | `96c410cdbcebe835bada4074c7fa36b994c3ce3d52979ba90202bd2d7af3ed0b` |

`qc` 从明确的标量响应出发，支持原始十进制与类型化两条路径。针对每个测量保留区间位置、直接反算、精确式估计、组内采用值与排除原因。实际复验包含[两个独立批次](../downstream/main.mbt)、[105 个真实谱位置](../downstream/sers.mbt)和[留出重拟合核对](../verification/levels.py)。这三种相邻工具仍由各自项目维护。

## 工程参照

[BioSeqs](https://github.com/paipai-Studio/BioSeqs/tree/dd7070b20fe5167ca85ac6879c2eb85deac64876) 的示例覆盖、跨目标工作流与精度限制说明，[floating](https://github.com/Luna-Flow/floating/tree/c5939232b5731c91484b77e4f4511ed74d27d2ea) 的数值语义、分发边界和外部符合性检查，[abc2midi](https://github.com/Milky2018/abc2midi/tree/316a1e7c4390df7617de634b6dbe50d93ce9af64) 的库/命令入口与可运行示例，作为质量参照。三者均声明 Apache-2.0。本仓库没有移植其实现、演示素材或测试语料。
