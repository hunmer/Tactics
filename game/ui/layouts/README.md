# 查找固定场景

从仓库根用 `rg --files game/ui/layouts -g '*.tscn'` 列出当前布局。已知控件名或文案时可直接查场景和绑定，例如 `rg -n 'PrepLaunchButton|出征' game/ui game/scenes game/scripts`。

- 战役页由 [SrpgScreen](../srpg/srpg_screen.gd) 路由，[各视图](../srpg/views/)加载对应布局。常用入口有[整备](prep.tscn)、[出征部署](prep_deployment.tscn)、[星盘](skilltree.tscn)和[城镇任务日志](town_journal.tscn)。
- [行动指令](battle_actions.tscn)、[单位详情](unit_detail.tscn)、[底部预测](forecast.tscn)及[沉浸式出招卡](immersive_hud.tscn)各自独立。
- 战斗外层见 [HUD](../../scenes/BattleHud.tscn)、[设置](../../scenes/BattleSettings.tscn)、[结算](../../scenes/BattleResult.tscn)。战场列表和剧情视频分别在 [Game](../../scenes/Game.tscn) 与 [StoryFlowPreview](../../scenes/StoryFlowPreview.tscn)。
- [固定与动态的边界及测试](../../../rules/ui-layout.md) · [组件画廊](../README.md)
