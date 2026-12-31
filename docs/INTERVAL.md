# 单次反算的 95% 区间

默认质控中的 `position` 是工作区内外判定，不表达置信水平。`Calibration::inverse_interval95` 是独立的可选推断。实现见 [interval.mbt](../interval.mbt)，示例见 [inverse95](../examples/inverse95/main.mbt)。

## 何时可以调用

只对一次实验中的一个固定未知浓度，输入事先确定的全部平行响应。假定浓度轴固定且误差可忽略，工作区内真实均值是一条有截距直线。各标准与新响应误差独立、正态、零均值，方差满足 Var(εᵢ)=σ²/wᵢ。精度比例已知，公共尺度 σ² 未知。m 次新响应有相同的相对精度 u，且独立于拟合。不得筛选数据后再套用未筛选的推断。

* OLS 使用 `noise=IndependentNormalEqualVariance`，所有 wᵢ 和 u 都为 1。
* WLS 使用 `noise=IndependentNormalKnownPrecisions("2.25")`，表示**每次**样品读数的相对精度为 2.25。u 与标准点使用同一输入尺度。若所有标准权重乘以 k，u 也要乘以 k。未确认时使用 `noise=Unconfirmed`。
* 软件无法从一批数值证明正态、独立、已知方差比、无系统偏差、线性或样品身份相同。请先检查实验设计和残差。公开 Hg 案例的跨批方差仅为估计，且失拟值得复核，因此不报告这类区间。

~~~sh
moon run examples/inverse95
~~~

合成标准响应为 0.98、3.01、5.04、6.99、8.98，对应 0 至 4。三条新读数为 4.95、5.02、5.03。输出点估计 2，自由度 3，区间约为 [1.9660162471, 2.0339837529]。命令示例另接受 `--ols-normal 标准CSV文本 y1 y2 …` 或 `--wls-normal u 标准CSV文本 y1 y2 …`，表示调用者已经确认相应假设。输入须为标准行。示例对不可用情形返回 JSON 原因及退出码 2。

## 推导和范围判断

依据 [NIST 单次校准区间](https://itl.nist.gov/div898/handbook/pmd/section5/pmd521.htm)的预测带反演思路。这里在固定相对精度下做带截距加权推广。令 a 为斜率，b 为截距，x̄ 和 ȳ 为带权标准均值，W=Σwᵢ，Sxx=Σwᵢ(xᵢ−x̄)²，ν=n−2，z 为 m 个样品响应的算术平均。下式全部使用**输入尺度**的精度，不混用诊断报告中均值归一的 SSE。

~~~text
s² = Σ wᵢ (yᵢ − a xᵢ − b)² / ν
T(x) = [z − (a x + b)] / [s √(1/(m u) + 1/W + (x − x̄)²/Sxx)]
~~~

在真 x 处，新样均值贡献 σ²/(m u)，拟合均值贡献 σ²[1/W+(x−x̄)²/Sxx]。正态独立误差下，该差与标准回归残差平方和独立，T 服从 ν 自由度的 t 分布。接受集合由 |T(x)| ≤ t₀.₉₇₅,ν 给出。平方两边后得到二次不等式。若斜率相对误差过大，其解集可能无界或分成两段，不能硬写成有限误差棒。

### 如何保留十进制判号

沿用[加权整数坐标](NUMERICS.md)。将新读数和标准响应对齐同一十进制网格。以下 Wᵢ、M、X、Y 在整数网格上，u 也放大到同一权重网格并写为 U/V。令

~~~text
zᵢ = MD Yᵢ − MC Xᵢ − K             E = Σ Wᵢ zᵢ²
r  = MD Σ Yⱼ* − m K                 p = m MC
t  = t_num / t_den
L  = ν MD U t_den²                   R = E t_num²
J  = R m² U
~~~

消去正分母后得到 `A X² + 2 B X + G ≤ 0`，其中

~~~text
A = L p² − J M²
B = J M Sx − L r p
G = L r² − R m V MD − J (D + Sx²)
Δ = B² − A G
~~~

要求 A>0、Δ>0。对候选点 X=P/Q，先判断 AP+BQ 的方向，再比较 (AP+BQ)² 与 ΔQ²，区分左右根。先核对**整个**集合落在标曲内部或边界，越界就给出原因，不裁短。最终对非负有限 binary64 的有序位模式做二分，返回左根向下、右根向上舍入的数。相对所用有理 t 近似，每端点与数学根相距不超过相邻的一步。点估计采用最接近值舍入。边界判定和显示值分开。

### 两条独立数值核对路径

* [t 值生成与核验](../verification/critical_values.py)以 x=√ν tan θ 将中央概率积分变成 cos^(ν−1)θ 的积分比。70 位 Decimal 递推，逐项验证 1–128 自由度的 0.975 分位数位于宽 10⁻¹⁸ 的相邻十进制区间，使用上端值。参见 [t 分布密度](https://www.itl.nist.gov/div898/handbook/eda/section3/eda3664.htm)和 [NIST 临界值表](https://www.itl.nist.gov/div898/handbook/eda/section3/eda3672.htm)。高精度复核不等同于形式证明。
* [独立反算脚本](../verification/intervals.py)按原始单位中心化，用 g=t²s²/(a²Sxx)、x̂=(z−b)/a、h=1/(m u)+1/W，求中心 x̄+(x̂−x̄)/(1−g) 和半径平方 g[(x̂−x̄)²+(1−g)Sxx h]/(1−g)²。用有理数检查每个报告边界包住数学根，且向内相邻的浮点数已越过该根。

| 不返回区间的情形 | 机器可读原因 |
|---|---|
| 未确认假设、权重模式不符 | `unconfirmed_error_model`、`calibration_noise_mismatch` |
| 无样品、样品精度无效、输入非法 | `no_sample_readings`、`invalid_sample_precision` 或带读数序号的错误 |
| ν 不在 1–128，或标准点少于 3 | `unsupported_df` 或拟合阶段错误 |
| 任一原样响应落区失败 | `reading i: outside_calibration` |
| 残差为零、反演集合无界 | `zero_residual_variance`、`unbounded_inverse_set` |
| 集合超出工作区或表示失败 | `interval_outside_calibration`、`interval_numeric_range` |
| 内部常量或宽度不满足不变量 | `invalid_critical_value`、`no_positive_width` |

**不要把有条件返回的区间解释成“返回后仍有 95% 保证”。** 名义频率来自完整重复实验的反演程序。拒绝显示越界集合或包含越界读数的组属于额外筛选，会改变已显示子集的覆盖率。它也不是全批同时置信带，未包括标准液配制误差、前处理、漂移、空白、权重估计误差或非线性模型不确定度。

## 合成检验

`moon build --target native --release` 后运行 `python3 verification/simulation.py --draws 1500`。固定 x=0…5，真实关系 y=2+3x，单条噪声标准差为 0.12/√w，新样每次三条。OLS 全部等权，WLS 标准权重为 1、4、1、2、4、2，新读数权重为 2。每一格包含 1,500 次独立生成的合成实验。下表是本次运行观察，不是实验室验证。

| 真 x | 模型 | 返回数 / 总数 | 返回区间包含真值 | 返回后覆盖比例 |
|---|---|---:|---:|---:|
| 2.3 | OLS | 1500 / 1500 | 1430 | 95.33% |
| 2.3 | WLS | 1500 / 1500 | 1437 | 95.80% |
| 0.08 | OLS | 515 / 1500 | 475 | 92.23% |
| 0.08 | WLS | 958 / 1500 | 909 | 94.89% |

例如靠近下界的 OLS 情形，有 756 个完整区间越界，另 229 个至少有一条响应的反算越界。两组都不报区间，不能只筛选出已返回的 515 个结果来证明方法具有 95% 覆盖。
