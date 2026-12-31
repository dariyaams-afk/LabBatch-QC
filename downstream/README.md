# 独立 MoonBit 工程 example/spectrum_qc

本目录有自己的 [moon.mod](moon.mod)、[moon.pkg](moon.pkg)、[入口](main.mbt)、[实测光谱适配](sers.mbt)与[四项测试](demo_wbtest.mbt)。根包不依赖它，Mooncakes 的 qc 源码包也不收录此目录。它只通过已安装模块的公开接口调用 qc。

### 先在仓库根目录用本地候选包运行

~~~sh
moon package --list
python3 verification/downstream.py --all
~~~

[验证程序](../verification/downstream.py)下载三个已发布包，核对各自 ZIP 的 SHA-256。将本仓库的候选源码包和三个已校验的公开包放入临时回环注册表。在临时新目录中，仅复制消费方源码，从不含 qc 声明的清单开始，真实运行 `moon add dariyaams-afk/qc@0.3.0`、逐文件校验、`moon check --deny-warn`、`moon test` 和 `moon run .`。临时 MOON_HOME 无凭据。此验证不能证明 qc 新版本已经发布。离线时 `--cache DIR` 指向含 `moonspectralprep.zip`、`moonjcamp.zip` 和 `robust_stats.zip` 的预取目录。

### 注册表已提供该版本时

将本目录单独复制到仓库之外。进入复制后的目录，运行以下命令。若注册表尚未提供 qc 0.3.0，请使用上一节的候选包复验。

~~~sh
moon check --deny-warn
moon test
moon run .
~~~

发布后的完整匿名流程在仓库根目录运行 `python3 verification/downstream.py --public --all`。公网失败时不会回退到本地。

## 如何分工

**合成红外谱**　`moonjcamp` 读取单条明示点对的 JCAMP-DX 记录，检查单位及缺失值。`moonspectralprep` 在 1000–1004 cm⁻¹ 做去弦基线积分。五个采样位置构成带斜背景的三角峰，积分恰为峰高的两倍。浓度 0、1、2 mg/L，面积为 1、4、5。示例精度权重为 1、2、1。`robust_stats.weighted_linear_regression` 独立核对斜率 2、截距 1.5。`qc.Calibration::from_weighted_standards` 只拟合一次，供两个批次的 `audit_samples` 调用。

~~~text
Synthetic IR / chord-corrected area / WLS
slope=2 intercept=1.5 robust_stats=match
IR-BAND B1 valid=2/3 last=above_range flags=invalid_replicates,insufficient_replicates
IR-BAND B2 valid=2/2 last=upper_endpoint flags=rsd_above_limit
~~~

程序还打印一个带原权重的 CSV 行。第二批两个极端浓度只用于故意触发重复性规则。外部预处理输出为 Double，qc 以其最短回读十进制做计算，不会复原光谱仪已舍弃的数字。

**实测 SERS**　同一工程的 `--window` 接收一列升序波数及五列同一基底的强度。它调用 `moonspectralprep` 在两个基线窗口计算均值，扣基线并积分，随后平均五个面积。驱动脚本只做列选择、物理行转换、传参和核对。它把 21 个平均响应交回本工程 `--fit-sers`，由 qc 重新拟合并验证整水平留出。原始数据为工作簿，无须伪造 JCAMP-DX 格式。见[来源与方法](../examples/public/sers/README.md)。

模块许可证、版本和分发摘要见[生态对照](../docs/ECOSYSTEM.md)。本目录只包含本项目编写的示例，没有复制三个依赖的实现。
