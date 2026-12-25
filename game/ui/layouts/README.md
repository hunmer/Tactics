# 固定 UI 场景

在 Godot 的文件系统面板打开 `res://ui/layouts/` 下的对应 `.tscn`，切到 2D 视图。布局由运行时直接实例化。要改位置，在场景中调整锚点、边距、容器间距和最小尺寸。容器管理的子节点由容器排版。

| 界面 | 场景文件名（省略 .tscn） |
| --- | --- |
| 战役标题、难度、存档、设置 | title、new_adventure、saves、settings |
| 世界地图、整备、技能星盘、商店 | worldmap、prep、prep_deployment、skilltree、shop |
| 装备替换、进化树 | prep_equipment、prep_promotion |
| 城镇快捷栏、任务日志、任务追踪、交互提示、环境、电影黑边、换装 | town_shortcuts、town_journal、town_tracker、town_hint、town_environment、town_letterbox、wardrobe |
| 剧情、背景、结算、胜负横幅 | dialogue、story_background、results、result_banner |
| 战场情报、兼容侧栏、托管偏好 | battle_intel、battle_sidebar、battle_preferences |
| 沉浸战斗双方角色卡与出招名 | immersive_hud |
| 行动、选择列表、兼容菜单、背包交换 | battle_actions、battle_picker、battle_menu、battle_trade |
| 单位详情、战技说明、底部预测、预测详情 | unit_detail、unit_detail_entry、battle_skill、forecast、battle_preview |
| 教学、胜负条件、升级、结果横幅、提示 | tutorial、battle_objectives、level_up、battle_banner、battle_toast |
| 节点光环头像 | node_portrait |
| 战斗行动序半身卡片 | turn_card |
| 战役底栏快捷键按钮 | footer_button |
| 游戏按钮牛皮纸底纹 | button_paper |
| 技能槽、物品格 | action_slot |
| 生命、魔力、经验条 | resource_meter |
| 状态徽章、任务目标 | info_row |
| 游戏 UI 画廊示例卡片、渐变标题栏 | game_ui_sample、gradient_heading |
| 工作室、热更新 | studio、reload_corner、reload_prompt |
| 兼容战役页 | campaign_save_select、campaign_hub、campaign_levels、campaign_shop、campaign_equipment |
| 通用弹窗、边框、帧率、组件展示 | modal、pixel_modal、frame、fps、uikit |

游戏 UI 组件画廊入口为 `res://scenes/test/gameuicomponentgallery.tscn`，按 F6 查看游戏主题下的透明 PNG 控件。

战场列表和剧情视频控件分别在 `res://scenes/Game.tscn`、`res://scenes/StoryFlowPreview.tscn`。战斗 HUD、设置和结算外层在同目录的 `BattleHud.tscn`、`BattleSettings.tscn`、`BattleResult.tscn`。

动态数据由控制脚本填充。预览中的列表可能为空，数值和说明文字可能为占位内容。战斗情报可切换页签查看其他面板。修改带 % 标记的唯一节点名时，同步更新脚本引用。

从仓库根目录运行 `python3 tools/run_contracts.py --test ui`，检查各布局在加载游戏数据前能否实例化。
