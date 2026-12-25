# 接入路径

从仓库根运行 `node tools/test_content_sdk_demo.mjs --serve`。驱动复制示例与 [SDK](../../../game/addons/game_content_sdk/CLAUDE.md)，写入临时连接配置和公钥，然后启动仅本机可用的服务。在驱动输出的临时工程中打开 [project.godot](../project.godot) 的副本。

[main.tscn](../main.tscn) 绑定 [main.gd](../main.gd)。先同步启动组，显示海岸。选择探索后再请求潟湖资源。下载失败时保留原画面并允许重试。

自动检查运行 `node tools/test_content_sdk_demo.mjs`。它验证导出内容、重复同步、断网重启和回滚。复查请求计数与离线流程见[示例说明](../README.md)。
