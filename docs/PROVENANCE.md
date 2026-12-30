# 来源、授权和 AI 辅助

## 代码与构建

项目从 [0a27564](https://github.com/dariyaams-afk/LabBatch-QC/commit/0a27564ea95fe64ec23cf93b888935d693263419) 继续开发。源码采用 [Apache License 2.0](../LICENSE)，与 [OSI 列表](https://opensource.org/license/apache-2-0) 和 [Apache 官方文本](https://www.apache.org/licenses/LICENSE-2.0.txt) 对应。许可证文件 SHA-256 为 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`。许可证文本与 [moon.mod](../moon.mod) 同步。

[MoonBit 核心库](https://github.com/moonbitlang/core/tree/1.0.0-rc3) 为标准库，Apache-2.0，附[第三方通知](https://github.com/moonbitlang/core/blob/1.0.0-rc3/NOTICE)。项目无外部 Mooncakes 依赖。二进制或单文件分发中如包含编译后的标准库，随附标准库通知。Node 内建文件 API 只用于 JS 目标读写。Python 参考、报告对照与候选包安装只依赖 Python 标准库。GitHub 工作流用官方 [actions/checkout](https://github.com/actions/checkout)（MIT）检出代码。构建工具、Node、Python 和 MSVC 均不随 Mooncakes 源码包分发。

实现采用公开的普通最小二乘和重复观测失拟分解。公式及依据见[数值说明](NUMERICS.md)。工程参照、相邻包版本和差异见[生态对照](ECOSYSTEM.md)。项目使用 MoonBit 官方接口、编译器生成的 mbti 和命令行工具。对照仓库的代码、测试、素材没有复制到项目中。

## 数据

* [五个演示输入](../examples/README.md)来自合成构造，包含原版两份例子。回归输入与[旧基线输出](../tests/regression/)只记录可公开的数值构造。
* [Dai 2026](https://doi.org/10.17632/6wyth849b8.1) 表 1 的六组数据属于原作者，依 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 署名使用。输入和本仓库下对应的 pb570 报告沿用该来源与许可。变更只包含标识、列名和软件计算的衍生统计及图表。详见[原文件说明](../examples/public/README.md)。Mooncakes 源码包排除此数据和生成报告。
* [NIST StRD Norris](https://www.itl.nist.gov/div898/strd/lls/data/Norris.shtml) 只用于外部数值核对。脚本读取使用者取得的原始数据文件。保留引用和来源核验，不随项目再分发原文件。
* 不含未获许可的实验室数据、患者记录、个人联系方式或第三方独有测试集。报告可重建原始测量，发送前须先确认数据分享权限。

## AI 辅助边界

开发使用 OpenAI Codex 辅助审阅现有代码、检索和比较公开接口、推导整数表示、实现 MoonBit 算法和适配层、设计测试、整理说明并运行验证。验收证据来自工具输出、失败回归、外部标准值、不同数学路径的独立脚本及导出文件检查。“独立”描述计算方法与来源，未宣称独立同行审查。AI 也参与了参考脚本的编写。评审时应能亲自解释范围判断、有效复测筛选和实验方法限制。没有将公开数据冒充自测，未模拟用户评价或主办方验收。
