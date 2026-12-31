# 来源、授权和 AI 辅助

## 代码与构建

本次 0.3.0 开发基于 [45fb2a1](https://github.com/dariyaams-afk/LabBatch-QC/commit/45fb2a172666c1f4cf09fdb049e75ea8e42ce45d)。项目从 [0a27564](https://github.com/dariyaams-afk/LabBatch-QC/commit/0a27564ea95fe64ec23cf93b888935d693263419) 继续开发。源码采用 [Apache License 2.0](../LICENSE)，与 [OSI 列表](https://opensource.org/license/apache-2-0) 和 [Apache 官方文本](https://www.apache.org/licenses/LICENSE-2.0.txt) 对应。许可证文件 SHA-256 为 `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30`。许可证文本与 [moon.mod](../moon.mod) 同步。

[MoonBit 核心库](https://github.com/moonbitlang/core/tree/1.0.0-rc3) 为标准库，Apache-2.0，附[第三方通知](https://github.com/moonbitlang/core/blob/1.0.0-rc3/NOTICE)。根模块无外部 Mooncakes 依赖。独立消费工程的三项外部依赖及许可列于[生态说明](ECOSYSTEM.md)。二进制或单文件分发中如包含编译后的标准库，随附标准库通知。Node 内建文件 API 只用于 JS 目标读写。Python 参考、报告对照与候选包安装只依赖 Python 标准库。浏览器测试使用锁定的 [playwright-core](https://github.com/microsoft/playwright)（Apache-2.0），不随离线页面分发。GitHub 工作流使用 [actions/checkout](https://github.com/actions/checkout)、[setup-node](https://github.com/actions/setup-node)、[upload-pages-artifact](https://github.com/actions/upload-pages-artifact)、[configure-pages](https://github.com/actions/configure-pages) 和 [deploy-pages](https://github.com/actions/deploy-pages)。构建工具、Node、Python 和 MSVC 均不随 Mooncakes 源码包分发。

实现采用普通与加权最小二乘、重复观测失拟分解及单次预测带反演。离线应用承接项目自有的 0.2.0 演示源码并适配当前工作树，构建过程和署名见[网页说明](../web/SOURCES.md)。软件界面截图来自本项目运行实况，展示的数据许可与文字说明相同。公式及依据见[数值说明](NUMERICS.md)。工程参照、相邻包版本和差异见[生态对照](ECOSYSTEM.md)。项目使用 MoonBit 官方接口、编译器生成的 mbti 和命令行工具。对照仓库的代码、测试、素材没有复制到项目中。

## 数据

* [六个本地示例](../examples/README.md)来自合成构造，包含原版两份例子。回归输入与[旧基线输出](../tests/regression/)只记录可公开的数值构造。
* [Fadhilah, Sulistyarti & Wiryawan 2026](https://doi.org/10.17632/b2g644nf5z.1) 的两批 UV–Vis 读数，应用于[未知样与加标案例](../examples/public/hg/README.md)。按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 摘录、逐格对照、重排、构造敏感性权重和重绘。保留源标签冲突的说明。
* [Lee, Lim & Ha 2026](https://doi.org/10.17632/fdkcn5m5fh.1) 的三个水样光谱工作簿和积分表，应用于[已知加标标曲](../examples/public/sers/README.md)。按 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 裁取分析窗口、平均同基底位置、转换浓度轴并重绘。原研究附带的程序不在本项目中执行或分发。
* [Dai 2026](https://doi.org/10.17632/6wyth849b8.1) 表 1 的六组数据属于原作者，依 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 署名使用。输入和本仓库下对应的 pb570 报告沿用该来源与许可。变更只包含标识、列名和软件计算的衍生统计及图表。详见[原文件说明](../examples/public/README.md)。Mooncakes 源码包排除此数据和生成报告。
* [NIST StRD Norris](https://www.itl.nist.gov/div898/strd/lls/data/Norris.shtml) 只用于外部数值核对。脚本读取使用者取得的原始数据文件。保留引用和来源核验，不随项目再分发原文件。
* 不含未获许可的实验室数据、患者记录、个人联系方式或第三方独有测试集。报告可重建原始测量，发送前须先确认数据分享权限。

## AI 辅助边界

开发使用 OpenAI Codex 辅助审阅现有代码、检索和比较公开接口、推导整数表示、实现 MoonBit 算法和适配层、设计测试、整理说明并运行验证。验收证据来自工具输出、失败回归、外部标准值、不同数学路径的独立脚本及导出文件检查。“独立”描述计算方法与来源，未宣称独立同行审查。AI 也参与了参考脚本的编写。评审时应能亲自解释范围判断、有效复测筛选和实验方法限制。没有将公开数据冒充自测，未模拟用户评价或主办方验收。
