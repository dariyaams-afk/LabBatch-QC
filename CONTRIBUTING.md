# 贡献指南

## 先提供可复现的差异

1. 使用合成或获准公开的最小 CSV。删除样品隐私与仪器路径，写清单位、预期输出、实际输出及 `moon version --all`。
2. 数值改变先新增会失败的测试，给出独立参考值、阈值语义和误差上限。修复后核对原始行、反算、有效数量、汇总和异常标志。不要用放宽容差使测试通过。
3. 新的公开类型请写明缺值、溢出和兼容策略。核心保持 MoonBit，文件适配、展示和验证代码单独放置。参考代码或数据须注明授权。请说明 AI 参与和人工复核方式。

## 本地命令

~~~sh
moon version --all
moon fmt
moon info
git diff --check
moon check --deny-warn
moon build
moon test
python3 verification/verify.py
python3 verification/examples.py
~~~

若计算或样式确实变化，先审查差异，再用 `python3 verification/examples.py --write` 更新已声明的样例报告。脚本只写 examples/reports 下的生成物。请同时更新受影响的说明和断言。

网页有更新时先核对实际脚本和源数据，用 `python3 web/build.py --refresh-offline` 更新单页。固定工具链的 `--check-offline` 必须能重建同一字节。按 [web/README.md](web/README.md) 准备浏览器并用 `--full` 测试外部消费者和实际下载。

在干净检出运行 `python3 verification/gate.py --clean`，依赖 Python 3.10+、Node 22.13+、MoonBit rc3 或兼容版本及系统 C 工具链。Windows 可用 py。检查涵盖四个目标、两种模式、生成报告重放、临时故障注入和本地回环安装。推送前查看实际 diff，不提交构建目录、私密资料和凭据。

## 发布复核

源码版本、命令行、下游清单和包检查脚本必须对应。保留 OLS 0.2.0 序列化，WLS 使用 0.3.0 模式。检查 `moon package --list` 和两次构建的归档摘要。发布者确认归属、许可与权限后，手动运行 `moon publish`。CI 不持有发布密钥。公开发布后使用 `python3 verification/package_check.py --public` 在临时工程匿名执行真实的 moon add、导入、调用和逐文件核对。另运行 `python3 verification/downstream.py --public --all` 核对真实生态消费。没有完成公网核验时，不应将回环结果表述为公网安装成功。
