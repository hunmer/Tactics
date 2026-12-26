# 开发约定

工程与测试入口见 [AGENTS.md](../AGENTS.md)。新 GDScript 文件开头用 `##` 说明职责。

- 内容 ID、图标 ID 保持稳定。种子避开路径和显示名，战斗、掉落、环境表现分用随机流，以便回放。
- 通过 [EquipmentData](../game/scripts/core/equipment.gd) 处理装备，用 [WeaponData.unit_weapon](../game/scripts/core/weapons.gd) 取实际武器。[技能与物品](../rules/skill-item-system.md)另有装配和选测入口。
- 视角按直角切换。建筑占格走 [BuildingLayout](../game/scripts/core/building_layout.gd)。外观键用于绘制，立绘、对白和语音沿用角色身份。内置媒体走 [SeedResolver](../game/scripts/studio/seed_content_resolver.gd)。
- 修改地图字段时同步核对[两端接口与类型](public-interfaces.md)。界面按[布局规则](../rules/ui-layout.md)和[设计约定](../DESIGN.md)处理。
