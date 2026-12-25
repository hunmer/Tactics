# 开发约定

[仓库约束](../AGENTS.md)规定验证顺序与调试方式。以下命令从仓库根执行，`res://` 相对 `game/`，独立示例有自己的工程根。

- Godot 4.7，GL Compatibility。GDScript 用 Tab、`snake_case.gd`，在文件开头用 `##` 写职责。启动与测试分别见[入口](entrypoints.md)、[测试](testing-and-quality.md)。
- 按[固定 UI 规则](../rules/ui-layout.md)在场景中布置固定节点，运行时填充值和动态列表。沿用 [DESIGN](../DESIGN.md)、[组件库](../game/ui/README.md)及[布局目录](../game/ui/layouts/README.md)。移动唯一节点时同步检查 `%名称` 引用。
- 内容 ID 和图标 ID 保持稳定。随机种子避开文件路径和显示名。战斗随机流、掉落、环境表现分开。装备逻辑集中在 `core/equipment.gd`，实际武器从 `WeaponData.unit_weapon()` 取。技能改动先读[技能与物品规则](../rules/skill-item-system.md)。
- 视角按 0、90、180、270 度切换。建筑占格统一走 `BuildingLayout`。外观键用于绘制，角色身份继续用于立绘、对白与语音。
- 修改地图字段时同步检查 Web 校验、类型声明、Godot 加载和两端测试，参照[接口对照](public-interfaces.md)。内置媒体由 `seed_content_resolver.gd` 解析。
- 纯文档或 headless 检查无需清理编辑器缓存。确需画面或断点时先读 [godot-debug](../.dsh/skills/godot-debug/SKILL.md)，确认新脚本已加载。展示验收另见[实录规则](../rules/game-recording.md)。
