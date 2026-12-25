# 《银泪烽烟》网页试玩

范围为序章、第一章和第二章，面向支持 WebGL 2 的桌面浏览器，使用键鼠操作。单线程 Godot Web 导出可直接放在 GitHub Pages 项目子目录，无需游戏服务器。Windows 入口和导出预设保持原样。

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

## 构建与回归

- `game-archive/scripts/web-sample.mjs` 用现有编译器读取正式剧情、关卡绑定和地图，以第二章为终点。工作室和调试入口不在试玩流程内。
- `tools/build_web.py` 使用临时工程导出到 `.tmp/export/web`。本次构建未压缩传输前约 251 MB，标题页累计约 72 MB。角色、剧情视频和战场分包按需下载，文件名包含内容摘要，加载前校验 SHA-256。
- `--probe` 单独生成 `.tmp/export/web-probe`。按工作流安装 playwright-core，设置 `NODE_PATH` 指向其 node_modules、`CHROME` 指向 Chromium 可执行文件后，运行 `node tools/web/smoke.cjs`。测试使用临时浏览器，在 `/Tactics/` 子路径检查两关数据，推进序章、进入第一章，确认战斗快照写入 IndexedDB，刷新并恢复第 1 回合。测试跳过演出，未覆盖完整通关。
- 已知问题包括部分剧情配乐缺失时沿用当前音乐，以及无头 Chromium 软件渲染出现 WebGL 缓冲区警告。发布前建议在目标设备检查帧率、音画及第二章通关。
