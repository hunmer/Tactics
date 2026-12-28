# UI 组件

在 Godot 打开 [游戏界面总览](../scenes/test/GameUIShowcase.tscn)，按 F6。上排选功能分组，下排选组件，底部显示来源场景。点击行动顺序候选可轮换单位，点击行动顺序栏里的头像可切换选中项。标注只读的页面用于查看布局。[预览脚本](../scripts/scenes/game_ui_showcase.gd) 使用临时队伍和示例数据。

先看[布局规则](../../rules/ui-layout.md)和[设计约定](../../DESIGN.md)。画廊展示可调样例，正式界面由模型提供数值。

| 需要 | 真实用法 | 实现 |
| --- | --- | --- |
| 通用按钮、输入、页签、媒体和容器 | [通用画廊](../scenes/test/UIComponentGallery.tscn) · [组件契约](../tests/ui_components_contract.gd) | [Pixel 组件](components/) · [UIFactory](../scripts/ui/ui_factory.gd) |
| 技能槽、物品格、资源条、状态、目标、旋转法阵、纸张装饰 | [战棋画廊](../scenes/test/gameuicomponentgallery.tscn) · [参数与预设](../scripts/scenes/game_ui_component_gallery.gd) | [SrpgUi](srpg/srpg_ui.gd) · [SrpgFrame](srpg/srpg_frame.gd) |
| 折带提示栏 | 战棋画廊 → 分隔与装饰 | [HintRibbon](layouts/hint_ribbon.tscn) 的 `text` 设置提示，`Accent.self_modulate` 设置折带颜色 |
| 战棋地图升级悬浮层 | [场内升级](layouts/level_up.tscn) · 提示与结算 → 升级 | 左上 `GrowthCard` 复用翼徽、银叶底板、渐变标题和职业图标。两列显示基础属性最终值与本次累计增量。底部 `LevelUpPanel` 保留对白和立绘。 |
| B1 银纹白翼升级 | [场内升级](layouts/level_up.tscn) · 战棋画廊 → 分隔与装饰 | [LevelUpBadge](layouts/level_up_badge.tscn) 的 `level` 使用最后一次升级的等级（1–999），`Accent/Title.text` 更换标题，`Accent.self_modulate` 单独调整翼饰色调。 |
| 战斗胜利 B1 和战斗失败 | [结算横幅](layouts/result_banner.tscn) · 战棋画廊 → 分隔与装饰 | [金色 Victory! 和红色 Defeat!](../assets/ui/battle_results/) 为 2176 × 544 的透明艺术字，等比居中显示。撤离与自定义标题保留文字。 |
| 按键提示 | 战棋画廊 → 图标 | [KeyPrompt](layouts/key_prompt.tscn) 的 `%Key` 和 `%Caption` 设置按键与说明，`Accent.self_modulate` 设置键帽颜色 |
| 属性图标与评级印章 | 战前整备 → 单位 · 战棋画廊 → 图标 | [StatIcons](srpg/srpg_stat_icons.gd) 从[共用图集](../assets/ui/prep_stats.png)取图。前 10 格为可换色的白色属性图标，后 6 格为保留原色和方向的 E 至 S 级印章。 |
| 武器类型 | 战棋画廊 → 图标 → 武器 | [白色透明 SVG](../assets/ui/weapon_types/) 按 `Enums.WEAPON_TYPES` 命名，包含剑、枪、斧、弓、魔法、暗魔法和杖。用 `self_modulate` 换色。 |
| 指令牌 | 战棋画廊 → 指令牌 | [CommandTag](layouts/command_tag.tscn) · [分层素材](../assets/ui/command_tags/) |
| 道具底板 | 战棋画廊 → 纸张装饰 → A2 / B3，可切换标准、加宽、加高 | [ItemPanel](layouts/item_panel.tscn) · [九宫格主题](theme/item_panels.tres) |
| 花纹线 | 战棋画廊 → 纸张装饰 → 花纹线 A2 / B2 / C2 | [PaperBorder](layouts/paper_border.tscn) · [平铺单元](../assets/ui/paper_borders/) |
| 单位简报 | 战棋画廊 → 资源与状态 → 单位简报，通过顶部阵营菜单同步切换底图与职业图标下方的纯白纹理圆环，`class_ring_filled` 控制白色圆心填充（默认镂空），点击左右箭头切换单位 | [UnitSummary](layouts/unit_summary.tscn) 的 `set_unit(姓名, 职业, 等级, 当前生命, 最大生命, 头像, 职业图, 徽章)` 设置内容，`switch_requested` 返回 -1 或 1。`set_faction(id)` 支持我方蓝 player、友军绿 ally、敌方红 enemy 和中立黄 other，空值或未知 ID 恢复原版。`Accent.self_modulate` 仅调整底图颜色。 |
| 增益和减益 | 战棋画廊 → 资源与状态 → 状态图标 | [SrpgInfoRow](srpg/srpg_info_row.gd) 的 `status_fill` 可选 `StatusFill.ORIGINAL` 原图、`HOLLOW` 镂空、`SOLID` 实心。后两种使用白色遮罩，`Accent.self_modulate` 控制颜色。 |
| 镂空状态条 | 战棋画廊 → 资源与状态 → 星月、月桂、霜翼、铁壁、蔷薇 | [OrnamentMeter](layouts/ornament_meter.tscn) 高 22，宽度可变。根节点的 `texture` 和 `self_modulate` 控制边框，`Bar` 单独设置数值与填充色。 |
| B2 百合卷草状态条 | 战前整备 → 角色资料 · 战棋画廊 → 资源与状态 | [LilyMeter](layouts/lily_meter.tscn) 使用原生 `ProgressBar` 的 `value` 和 `max_value`。填充高 16，左右各留 28，上下各留 6。根节点 `self_modulate` 控制填充色，`Accent.self_modulate` 控制框色。 |
| 装饰文字框 | 战棋画廊 → 分隔与装饰 → B2 百合卷草、C1 紫晶鸦翼 | [OrnamentTitle](layouts/ornament_title.tscn) 用 `preset` 切换款式，`text` 填写标题，`Accent.self_modulate` 调整框色。着色器去黑底，加宽时仅延展中间横线。 |
| C1 星月绳结头像框 | 战棋画廊 → 星盘与法阵 | [StarMoonPortrait](layouts/star_moon_portrait.tscn) 继承光环头像。设置 `Portrait.texture` 更换头像，根节点 `self_modulate` 单独调整[边框](../assets/ui/portrait_frames/star_moon_c1.png)颜色。 |

### 花纹线

实例化 `res://ui/layouts/paper_border.tscn`，用 `preset` 选择银灰花格、铃花藤蔓或白银绳结。高度决定纹样大小，宽度决定平铺范围。通过 `ink_color` 调整花纹颜色，根节点的 `color` 控制纸底，设为 `Color.TRANSPARENT` 可叠在已有纸面上。

### 道具底板

实例化 `res://ui/layouts/item_panel.tscn`，设置 `Accent.theme_type_variation` 选择 A2 银叶藏书纸（`SilverleafPanel`，默认）或 B3 月桂窗棂（`LaurelPanel`）。调整根控件尺寸即可拉伸，`Accent.self_modulate` 单独控制底色。文案可作为根控件的另一个子节点添加。

[两张原图](../assets/ui/item_panels/)按 404 × 184 导入。主题用 `region_rect` 排除黑边，固定角花，仅伸缩中段。修改导入尺寸时需同步调整取图区域和九宫格边距。

### 指令牌

在场景中实例化 `res://ui/layouts/command_tag.tscn`，连接 `pressed`。通过 `preset` 选择确认、返回、切换、菜单、技能、装备、物品或地图。原图按键为 1012×240，功能菜单为 1082×257。调整控件尺寸时，各层一起等比居中，空余位置保持透明。

- 按键字母和文案都由 `Label` 使用系统字体绘制。`caption` 留空显示预设英文名称。`custom_icon` 可替换左侧字母或图标，清空后恢复预设。
- `inset_color`、`plate_color`、`icon_color`、`text_color` 分别调整键帽、底板、左侧字母或图标、右侧文案。画廊的「中文文案」开关可预览文字替换，「重置」恢复初始配色和英文名称。

### 通用约定

- 动态通用按钮走 `UIFactory.button`，全局 `Sfx` 已负责发声。单独使用 [PixelButton](components/pixel_button.gd) 时避免叠加组件音效。未配置独立总线时走 `Master`。
- [横向页签](components/pixel_tabs.gd) 使用原生 TabContainer 信号。[竖向页签](components/pixel_tabs_vertical.gd) 的真实页容器在 `tabs`。单值选择用 `PixelOptionButton`，动作菜单用 `PixelDropdown`。
- 画廊的尺寸、色调和不透明度对所有示例生效。分类预设在切换时保留，重置会清空各分类。头像状态层默认隐藏，纸面装饰通过 `set_paper_decor` 切换，关闭后恢复原边框。用 `set_border_color(Color.TRANSPARENT)` 恢复主题色。
- 内置视频示例使用 Theora `.ogv`。headless 能断言播放状态、信号与进度，听感和画面仍需单独验收。
