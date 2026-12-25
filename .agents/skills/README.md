# Tactics 技能索引

按任务查找技能。点击技能名查看输入要求、执行步骤和示例。

## 战场与地形

| 技能 | 用途 |
| --- | --- |
| [iso-tactical-map](iso-tactical-map/SKILL.md) | 指定网格尺寸和地表材质，生成完整、无植被的等距战棋地图原图。 |
| [battlefield-from-image](battlefield-from-image/SKILL.md) | 将等距原图拆成地块、建筑四向图和占地数据，打包为含 BattlefieldLoader JSON 的可玩地图。 |
| [terrain-tile-3x3](terrain-tile-3x3/SKILL.md) | 参考现有地块生成九宫格，切分并缩回游戏原尺寸，保留轮廓和配色风格。 |
| [plant-sprite-3x3](plant-sprite-3x3/SKILL.md) | 按现有植被的相对大小和画风，批量制作花草、灌木、蘑菇等透明精灵。 |
| [tree-sprite-3x3](tree-sprite-3x3/SKILL.md) | 参考现有树木制作新树种或季节变体，默认用 1×4 横排，也支持 3×3。 |

## 建筑

| 技能 | 用途 |
| --- | --- |
| [building-rotation-variants](building-rotation-variants/SKILL.md) | 给已有建筑图集更换材质或风格，保持各帧朝向和原图布局。 |
| [building-image-to-3d](building-image-to-3d/SKILL.md) | 从等距图、四向图或配方生成参数化建筑模型，导出 GLB 并在 Godot 地图上检查落位和遮挡。 |
| [building-shadow-check](building-shadow-check/SKILL.md) | 按地图和建筑 ID 排查悬浮、地基阴影、占地缺失和四向错位，输出对照图与冲突报告。 |

## 角色、换装与动作

| 技能 | 用途 |
| --- | --- |
| [sprite-style-transfer](sprite-style-transfer/SKILL.md) | 将角色插画转成与现有 NPC 图集比例、描边和配色一致的透明精灵。 |
| [cast-outfit-pipeline](cast-outfit-pipeline/SKILL.md) | **做完整角色**。直接用人物设定图生成五向待机和动作（42 个动作、284 帧），拆出头发和服装，可接入换装插件。 |
| [outfit-atlas-transfer](outfit-atlas-transfer/SKILL.md) | **只换装备**。用无头装备三视图复用已有动作（36 个动作、338 帧），输出两张 16 色服装图集和试穿预览。 |
| [character-action-loop-3x3](character-action-loop-3x3/SKILL.md) | 从单张角色图生成九宫格循环视频，同时展示待机、奔跑、攻击、受击等九种战斗动作。 |
| [mount-sprite-actions](mount-sprite-actions/SKILL.md) | 制作坐骑八向 12 帧循环和侧向 16 帧动作，拆分图层并校准骑姿、握点与体型。 |
| [weapon-equip-system](weapon-equip-system/SKILL.md) | 制作透明像素武器，结合角色图集或默认素体生成持械挥击动画。 |

## 战斗技能与配音

| 技能 | 用途 |
| --- | --- |
| [battle-skill-fx](battle-skill-fx/SKILL.md) | 配置职业技能、选格范围、像素特效、音效和伤害或治疗时机，排查预览与实战差异。 |
| [skill-icon-evo-sheet](skill-icon-evo-sheet/SKILL.md) | 按属性生成技能图标，每张含 5 条技能线、每条 10 级，切分为 128×128 手绘风或 32×32 像素风图标。 |
| [battle-voice-ja](battle-voice-ja/SKILL.md) | 按角色声线制作或补录日语台词，切分语音合辑、核对声线并导入游戏档案和 Godot 图鉴。 |

## 场景与剧情演出

| 技能 | 用途 |
| --- | --- |
| [hd2d-battle-scene](hd2d-battle-scene/SKILL.md) | 制作 16:9 侧视 HD-2D 战斗背景，为角色预留平坦地面，也可清除截图中的角色和界面。 |
| [scene-animate](scene-animate/SKILL.md) | 将静态场景重绘为像素动画或按原画分层制作循环动画，输出 MP4、GIF 和交互式 WebGL2 网页。 |
| [story-cutscene-3d-anime](story-cutscene-3d-anime/SKILL.md) | 从 `story/videos/cv*.md` 剧本生成分镜，制作带日语配音、音效和配乐的多镜头 3D 动漫过场。 |
