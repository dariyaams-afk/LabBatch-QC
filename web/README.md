# 单文件离线复核台

双击 [LabBatch-QC.html](LabBatch-QC.html)。页面在浏览器内计算，内置数据来自公开与合成 CSV。首次打开默认是有三条外推的 S2。点击页首 S2+3、残差点或样品 ID 查看来源；点击「OLS / WLS 留出对照」检查整水平误差。只带标准点的标曲也能运行。

![实际界面](../docs/images/overview.png)

### 构建

从仓库根目录使用 moonc 1.0.0-rc3+59b6157b9 和 Python 3.10+。Windows 用 `py` 替代 `python3`。

~~~sh
python3 web/build.py
python3 web/build.py --check-offline
python3 -m http.server 8765 --bind 127.0.0.1 --directory web/dist
~~~

输出物是 `web/dist/index.html`。可直接离线打开，或访问 [本机预览](http://127.0.0.1:8765/)。源码更新后，核对差异再执行 `python3 web/build.py --refresh-offline` 同步仓库单文件。生成时只替换编译模块末尾的导出绑定，在专用 Worker 内调用 MoonBit。内容安全策略用脚本摘要白名单，禁用外部请求、表单提交和插件。运行网页无需 npm、后端或分发包登录。

* [cmd/web](../cmd/web/bridge.mbt) 导出严格 UTF-8 解码、批次审计与整水平验证。它直接导入本仓库的 qc 和 report。图表来自 MoonBit 离线报告中的两个 SVG。
* [ui.js](ui.js) 处理文件选择、批次切换、检索、对话框和结果展示。[worker.js](worker.js) 只传参和传回输出。没有复制回归、区间、SD 或 RSD 计算。换批和超时会停止旧线程。导出来自未筛选的完整报告。
* 一次可选择多份文件，最多在内存中保留 8 个本地批次。单份上限 1 MiB 和 5,000 个换行分段，末尾换行也占一段。线程超时 30 秒。超限时建议 CLI。导入默认按四列 OLS 处理。已有第五列时到「参数」显式选择 WLS，或粘贴时选 WLS。不要为了继续计算静默移除权重列。
* 案例切换到 WLS 时读入**已提供**权重的另一份 CSV。改动内置文本会创建本地副本，原表对照只显示在未改动的案例。空白、标签和单位只按约定处理。展示数字采用紧凑舍入，精确位置和原行请在追溯或 JSON 中检查。
* 页面不主动持久化输入。公开站点初次加载仍由托管方接收普通网页请求。隐私要求高时下载单文件，在可信浏览器离线打开。手动保存的文件会包含样品 ID、备注和原始记录，未经授权请勿共享。

### 浏览器复核

在仓库根目录运行，Node.js 22.13+。优先设置 `QC_BROWSER` 为本机 Chrome 或 Edge 可执行文件的绝对路径。未设置时可用以下命令下载测试专用 Chromium。只有测试驱动需要安装依赖。

~~~sh
moon build
python3 web/build.py
npm ci --prefix web --ignore-scripts --no-audit --no-fund
node web/node_modules/playwright-core/cli.js install chromium
node web/e2e.cjs
node web/e2e.cjs --http
~~~

如需独立复验 Firefox，可用 `node web/node_modules/playwright-core/cli.js install firefox` 安装 Playwright 的 Firefox。清除 `QC_BROWSER` 自定义路径，设置 `QC_ENGINE=firefox` 后运行同一脚本。下载动作之间至少留出 220 ms，避免自动化连续触发时浏览器抑制下载。每份文件只点击一次，仍需收到真实下载事件并通过字节比较。

`file://` 测试关闭网络。`--http` 只在 127.0.0.1 的临时端口提供同一 HTML，模拟 Pages 的仓库子路径。测试真实下载 HTML、CSV、JSON 和留出结果，使用 Wasm CLI 重新生成并逐字节比较；另测多文件、错误定位、更正、恶意文本、UTF-8、CRLF、窗口宽度、导出锁定及离线流量。`QC_HTML` 可指定另一份本地 HTML，`QC_SHOTS` 可指定截图输出目录。

### GitHub Pages

托管目标为 [项目 Pages](https://dariyaams-afk.github.io/LabBatch-QC/)。是否可用以实际部署为准。仓库维护者在 **Settings → Pages → Build and deployment** 选择 **GitHub Actions**。待发布授权和同一提交的普通 CI 通过后，在 **Actions → CI → Run workflow** 选择 `main`，勾选 `pages`。手动任务先重跑完整验证，随后只上传 `web/dist`，成功后在 `github-pages` 环境查看 URL。普通推送、PR 和未勾选的手动运行都不会部署。工作流不发布 Mooncakes 包。

[应用代码来源与署名](SOURCES.md) · [MoonBit core 通知](NOTICE) · [许可证](../LICENSE)
