# 故障定位

### 修改 last_scene 后为什么仍进入战役？

当前主入口由 [project.godot](../game/project.godot) 决定。最近场景只在部分路径记录，详见[启动配置](../game/config/README.md)。

### 项目能打开，为什么关卡或资源没有更新？

先确定使用的是已发布版本、本机 live 还是预览快照。数字版本不会跟随草稿变化。本机同步核对 `STUDIO_SYNC_ROOT` 与服务器发布目录、清单身份及资源哈希。战场热更新按[验收说明](../docs/content_sdk_acceptance.md)检查监听和提交阶段。

### 预览能进门，发布后却找不到目标？

预览可按文档 ID 查工作区已保存的地图。正式冒险通过 `CampaignSession.load_scene_map` 查战役内的场景关卡。核对两张地图都已纳入发布，`to.map` 使用文档 ID，且落点可站立。见[出入口说明](../docs/scene_portals.md)。

### NPC 对话从哪里查？

自动气泡查 `town_bubbles.gd`，交互查 `town_dialogue.gd`，任务窗口查 `town_sidequests.gd`。含走位和运镜的片段查[地图剧场](../docs/map_cutscenes.md)。战斗对白查 `battle_talk.gd`，战斗剧情幕查 `battle_story_flow.gd`。

### 测试文件存在，运行器却找不到？

先检查[登记差异](testing-and-quality.md)，再区分普通脚本、探针和辅助夹具。Windows 启动进程失败时检查 `--godot` 和 `GODOT`。
