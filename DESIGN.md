# Tactics UI 设计约定

目标是让玩家在深色战场上快速区分主操作、风险和当前焦点。主操作用强调色，次操作退到深底，危险操作用红色。焦点用透明底和 1 px 强调色描边，切换状态时文字和图标不跳动。

## 主题与布局

- 从 [ComponentTheme](game/ui/theme/component_theme.gd) 取间距、圆角、字号、边距和主题变体，从 [UITheme](game/scripts/ui/ui_theme.gd) 取色。微调以已有常量换算并注明原因。界面之间隔离可变主题。哥特风格沿用同一套变体，新增样式和九宫格在主题层定义。
- 白色透明素材只给图层（`self_modulate`）或样式着色，避免父级染色影响文字。牌匾底色收在尖角内，四周不加黄色投影。[SrpgAssets](game/ui/srpg/srpg_assets.gd) 处理图片路径和立绘朝向，缺图需提示，空头像显示占位。对话立绘无框、贴合对话框并相向。视觉依据见[原型交接](handoff/2026-12-02-srpg-ui-prototype.md)。
- 遵循[固定布局](rules/ui-layout.md)。普通页面用 `PixelMargin` 包住 `PixelVBox`，行与网格用 `PixelHBox`、`PixelGrid`，居中用 `PixelCenter`。卡片外观交给 `PixelPanel`，容器内用尺寸标志和最小尺寸排版。长内容用 `PixelScroll` 纵向滚动，横向溢出时重新排版。地图连线、星盘与法阵可自绘，坐标归一化。装饰允许越界，文字和操作必须可达。
- 保留原生键盘行为。页面快捷键走 `_unhandled_input` 和原生动作，弹层关闭后焦点回到触发控件。新增响应式界面须在 1024×640 与 1920×1080 核对实际裁切、遮挡和焦点。

## 战棋界面

[SrpgScreen](game/ui/srpg/srpg_screen.gd) 维护场景与动作路由。视图展示[适配器](game/scripts/campaign/srpg_campaign_adapter.gd)提供的数据，使用稳定的实体 ID 发请求。真实结算、解锁和写档留给场景与系统。

- [战场 HUD](game/ui/srpg/srpg_battle_hud.gd) 保持全幅，避免右侧栏遮挡棋盘。行动序和小地图共用底边，给底部对称预测面板让位，悬停情报放在上方。行动序允许水平滚动，仅切换选中单位时自动定位，以免打断手动浏览。
- [预测](game/ui/srpg/srpg_combat_forecast.gd) 展示预计算值。区分“不可用”和“预览中不可切换”，显示相应原因。空数据保留占位。只有可用、允许选择且 ID 有效的技能才发送 `battle.select_skill`。
- [整备](game/ui/srpg/views/srpg_prep_view.gd) 的库存按空间调整列数，装备替换通过弹层完成，`prep.equip` 使用 `entry_id`。

## 验收

`node --test tools/game_rules.test.mjs` 检查通用组件直接写颜色和样式、视图直接调用战斗系统及固定场景绑定。用 `python3 tools/run_contracts.py --test <名称...>` 选测。

| 改动 | 契约 |
| --- | --- |
| 主题、按钮、容器、焦点与[组件画廊](game/ui/README.md) | [ui_components](game/tests/ui_components_contract.gd) |
| 页面边界、长文本、不同视口、装备请求 | [srpg_ui](game/tests/srpg_ui_contract.gd) |
| HUD、行动序、预测与战斗菜单 | [battle_ui_components](game/tests/battle_ui_components_contract.gd) |
