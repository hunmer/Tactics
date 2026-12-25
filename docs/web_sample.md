# 《银泪烽烟》网页试玩

范围为序章、第一章和第二章，面向支持 WebGL 2 和 DecompressionStream 的桌面浏览器，使用键鼠操作。单线程 Godot Web 导出可直接放在 GitHub Pages 项目子目录，无需游戏服务器。Windows 入口和导出预设保持原样。

## 本机试玩

准备 Node.js 24、Python 3、Godot 4.7.2 和同版本导出模板。在仓库根目录执行

```powershell
npm ci --prefix game-archive --ignore-scripts --omit=dev
python3 tools/build_web.py
python3 -m http.server 8067 --bind 127.0.0.1 --directory .tmp/export/web
```

已有归档项目依赖时可跳过安装。可用 `--godot <可执行文件>` 指定引擎，用 `--template <web_nothreads_release.zip>` 指定单线程模板。通过 [本机地址](http://127.0.0.1:8067/) 打开，点击「进入游戏」。线上需使用 HTTPS，不能双击 HTML 运行。

存档使用当前浏览器的 IndexedDB。保存后等待数秒再刷新，选择继续征程并恢复战斗。更换站点、端口或浏览器不会迁移存档。隐私模式和清除站点数据可能导致存档丢失。

## 发布到 GitHub Pages

1. 将工作流和相关源文件推送到默认分支。在仓库 Settings → Pages → Build and deployment 将 Source 设为 GitHub Actions。
2. 在 Actions → Web sample → Run workflow 选择 `main`。默认只运行浏览器测试并上传静态站点构件。需要公开发布时勾选 `deploy`，仅 `main` 可部署。
3. 等待 `publish` 成功，打开该任务输出的站点地址，验证新建冒险、战斗和刷新续玩。不要提交导出目录或把测试包部署到线上。

## 加载与故障恢复

- 首次到达标题页约 35 MB。剧情、角色、配乐和战场分包按需下载。首次进入整备前会下载约 67 MB 的战场包，页面显示当前分包的百分比和已下载容量。点击「开始出征」后显示队伍保存、战场读取、地形和界面初始化的阶段进度。
- 连续 15 秒没有数据、单次请求超过 5 分钟、网络错误、文件截断或 SHA-256 校验失败时，分别等待 1 秒、2 秒再重试，最多重试两次。重试绕过本地缓存，重新下载当前文件。重试耗尽会提示重新加载或返回游戏重试。
- 战场初始化单个阶段超过 60 秒会提供重新加载入口。浏览器主线程被完全阻塞时，页面计时器也会暂停。遇到这种情况可刷新后恢复存档。

## 构建与回归

- `game-archive/scripts/web-sample.mjs` 用现有编译器读取正式剧情、关卡绑定和地图，以第二章为终点。工作室和调试入口不在试玩流程内。
- `tools/build_web.py` 使用临时工程导出到 `.tmp/export/web`。引擎和主资源包使用 gzip 压缩，浏览器校验后解压，无需 Pages 配置响应头。升级 Godot 时需要核对加载器的请求和重试逻辑。网页端降低 3D 内部渲染分辨率和方向光阴影贴图尺寸，保留原始界面分辨率。
- 序章到第二章的 9 个配乐引用优先使用同名原曲。缺失时按剧情匹配项目曲库中的 5 首音乐，映射见 `story_captions_overlay.gd` 的 `STORY_TRACKS`。
- `--probe` 单独生成 `.tmp/export/web-probe`。按工作流安装 playwright-core，设置 `NODE_PATH` 指向其 node_modules、`CHROME` 指向 Chromium 可执行文件后，运行 `node tools/web/smoke.cjs`。
- 测试在临时浏览器的 `/Tactics/` 子路径模拟停滞、内容损坏、离线及 HTTP 503，推进序章，点击出征，确认战斗快照写入 IndexedDB，刷新恢复第 1 回合。两场战斗均由项目战斗模拟器按正式关卡规则运行，胜利后走战役结算并核对终章存档。测试跳过演出，未逐回合手动操作。
- 无头 Chromium 使用软件渲染，可能出现 WebGL 缓冲区警告。发布前建议在目标设备检查帧率、画面和声音。
