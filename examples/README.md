# 可复现实例

从仓库根目录运行。public 下的资料来自三个注明 DOI 的公开数据集，其余输入均为合成数据。例中阈值仅用于演示。每个文件一次拟合，请勿把不同波长或不同方法的标准直接拼在一起。

| 文件 | 设定 | 可独立核查的结果 |
|---|---|---|
| [Hg²⁺ 两批数据](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/hg/README.md) | 公开 UV–Vis，未加标样及三种加标量各 3 次 | S2+3 的计入数随模型从 0/3 变为 3/3。查看整水平留出结果再判断。 |
| [SERS 加标水样](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/sers/README.md) | 3 批 × 7 个基底，每基底 5 个位置 | 按基底平均，用对数浓度拟合。全部为已知加标，未声称有未知样。 |
| [edge_wls.csv](edge_wls.csv) | 合成 WLS，权重 1、2、1 | 同一显示值的端点、内部与外推结果分别保留，用 `--model wls` 运行。 |
| [uv_vis.csv](uv_vis.csv) | 浓度 mg/L，吸光度无量纲，5%，3 次 | 直线 y = 0.1x + 0.1。UV-01 共 3 次有效，均值 0.753333… mg/L。两端响应 0.100 与 0.300 有效。0.099 与 0.301 保留并排除。 |
| [fluorescence.csv](fluorescence.csv) | 荧光猝灭，浓度 µmol/L，强度 a.u.，5%，3 次 | 负斜率 −167.5，4 个水平各 2 次。总残差平方和 35，纯误差 32，失拟 3。FL-02 的 1008 低于浓度下界，650 保留，FL-03 的 470 超过上界。 |
| [parallel_qc.csv](parallel_qc.csv) | 浓度 mg/L，响应 a.u.，5%，3 次 | 交错的样品 A 三次有效，均值 1、SD 0.02、RSD 2%。B 的 RSD 为 33.333…%。C,复测共 3 次，9 越界，有效 2 次。D 全越界，blank 的 RSD 未定义，E 仅一次。 |
| [known_line.csv](known_line.csv) | 5%，3 次 | 原版直线 y = 2x + 1。A 的均值 1.05，B 的原始外推值 4。 |
| [negative_slope.csv](negative_slope.csv) | 10%，2 次 | 原版直线 y = −2x + 5，unknown 的均值 0.55。 |
| [public/pb570.csv](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/pb570.csv) | 六个公开标准点，mg/L，570 nm | 仅校准，无未知样，无纯误差自由度。[来源、许可和改动](https://github.com/dariyaams-afk/LabBatch-QC/blob/main/examples/public/README.md)。 |

```sh
moon run cmd/main -- --file examples/uv_vis.csv --rsd 5 --min-replicates 3
moon run cmd/main -- --file examples/fluorescence.csv --rsd 5 --min-replicates 3
moon run cmd/main -- --file examples/parallel_qc.csv --rsd 5 --min-replicates 3
```

“端点,复测”用于故意把最低和最高标准响应放进同组，演示“在范围内”和“重复性可接受”是两个不同问题。实际数据应只把同一样品的重复测定归到相同 ID。
