# 场景脚本分工

## 冒险档案

[会话](../scripts/campaign/campaign_session.gd) 持有当前档案、出征令牌和结算结果。[档案模块](../scripts/campaign/campaign_profiles.gd) 处理建档、主备选择、改名、复制和出征快照。修改格式先看[编解码](../scripts/campaign/campaign_profile_codec.gd)，修改原子写入和备份先看[磁盘存储](../scripts/campaign/campaign_profile_store.gd)。

[战役装备](../scripts/campaign/campaign_equipment.gd) 在会话提供的副本上处理装卸、补领、转职、装扮与队伍配置。写入和通知顺序见[整备提交](../../docs/campaign_loop.md#整备提交)。

[战役项目](../scripts/campaign/campaign_project.gd) 持有项目身份、安装来源与关卡加载器。首次打开、热重载和失败回滚共用 `activate()`。项目名、存档目录与内容版本的关系见[读档路径](../../docs/archive_flow.md)。

[战役热重载](../scripts/campaign/campaign_live_reload.gd) 负责准备候选、复核项目身份和保存新出征态。场景预建与交接由[战场控制器](../scripts/battle/battle_hot_reload.gd)负责。失败回滚见[战役热重载事务](../../docs/campaign_loop.md#战役热重载)。

## 自由漫步

- [campaign_main.gd](../scripts/scenes/campaign_main.gd) 组织切图和转场，[campaign_town.gd](../scripts/scenes/campaign_town.gd) 装配棋盘、居民、交互与入场剧场。正式冒险读战役内的场景，工作室预览跨图用 [workspace_scenes.gd](../scripts/studio/workspace_scenes.gd)。
- [town_cutscene_host.gd](../scripts/scenes/town_cutscene_host.gd) 为 [cutscene_player.gd](../scripts/story/cutscene_player.gd) 提供寻路、朝向、运镜、气泡和旁白。选项及数据格式见[地图剧场](../../docs/map_cutscenes.md)。
- [town_journal.gd](../scripts/scenes/town_journal.gd) 显示任务和追踪，[town_markers.gd](../scripts/scenes/town_markers.gd) 显示标记。[town_ambience.gd](../scripts/audio/town_ambience.gd) 按附近居民、水域、营火、树木和昼夜混音，每类音源共用一轨。

## 战斗

| 脚本 | 修改范围 |
| --- | --- |
| [battle.gd](../scripts/scenes/battle.gd) | 战斗状态、行动响应、组件装配与胜负判定 |
| [battle_startup.gd](../scripts/battle/battle_startup.gd) | 统一调度普通启动与预建接管，管理战前对话、教学卡、遭遇演出和首回合。详见[开场与恢复](entrypoints.md#战斗开场与恢复) |
| [battle_input.gd](../scripts/battle/battle_input.gd) | 分发 GUI 前后的键鼠与手势事件。城镇共用方向键和缩放，战斗场景负责选格、行动与镜头响应 |
| [battle_range_preview.gd](../scripts/battle/battle_range_preview.gd) | 选择路径、攻击站位、危险格和夹击标记。复用 [battle_threat_data.gd](../scripts/battle/battle_threat_data.gd) 计算范围，由 [range_overlay.gd](../scripts/battle/range_overlay.gd) 绘制 |
| [battle_movement.gd](../scripts/battle/battle_movement.gd) | 玩家寻路和移动、原地菜单、上下马与撤销。Esc 先退出子菜单，再撤销移动。确认行动或回溯后清空待撤销记录 |
| [turn_director.gd](../scripts/battle/turn_director.gd) | 敌方与托管使用各自的 AI 决策，共用移动和行动分发。敌方逐单位提交快照，托管保留我方行动收尾逻辑 |
| [battle_action_execution.gd](../scripts/battle/battle_action_execution.gd) | 按顺序处理对话、普攻、技能或物品的结算与演出。手动行动收尾时记录历史、提交快照并检查胜负 |
| [battle_action_resolver.gd](../scripts/battle/battle_action_resolver.gd) | 调用规则系统结算，输出行动结果 |
| [battle_action_presentation.gd](../scripts/battle/battle_action_presentation.gd) | 消费已结算事件，刷新角色、移除死者、显示奖励 |
| [battle_handoff_flow.gd](../scripts/battle/battle_handoff_flow.gd) | 玩家行动交接、Q/E 选人和镜头聚焦 |
| [battle_rewind_preview.gd](../scripts/battle/battle_rewind_preview.gd) | 临时角色预览和倒放，场景负责提交快照 |
| [battle_tutorial.gd](../scripts/battle/battle_tutorial.gd)、[battle_talk.gd](../scripts/battle/battle_talk.gd) | 教学卡和剧情身份对白 |
| [battle_environment.gd](../scripts/iso/battle_environment.gd)、[battle_steps.gd](../scripts/iso/battle_steps.gd) | 环境节点管理分块和渲染批次。脚步模块根据地表、积雪与湿度处理压草、足迹和水波，区块卸载时清理格位 |
| [battle_landscape.gd](../scripts/iso/battle_landscape.gd) | 管理远景、雾和景深。用角色与光标位置调整前景清晰区，进出室内时切换叠层 |
| [battle_vegetation.gd](../scripts/iso/battle_vegetation.gd) | 映射树木与植物骨架，缓存风摆材质，按区块采样草丛、普通落叶和枫叶 |
| [battle_lighting.gd](../scripts/iso/battle_lighting.gd) | 计算斜光落点与半径，同步灯具、火盆、点光源与光晕。详见[植被与灯光](../../docs/lumina_effects.md#植被与灯光) |
| [battle_water.gd](../scripts/iso/battle_water.gd) | 分块构建水面与瀑布，维护岸边倒影、火光和水面材质。跨块规则见[水体渲染](../../docs/lumina_effects.md#水体渲染) |
| [battle_weather.gd](../scripts/iso/battle_weather.gd) | 推进降水、雷电、积水和融雪，按变化格更新积雪遮蔽。重建地形时保留天气进度 |
| [battlefield_stream.gd](../scripts/iso/battlefield_stream.gd) | 战场视觉分块，逻辑格网保留完整 |
| [srpg_battle_adapter.gd](../scripts/battle/srpg_battle_adapter.gd) | 翻译战斗数据给 HUD，布局查[场景表](../ui/layouts/README.md) |
