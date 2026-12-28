# 「内置战棋内容」素材迁移

固定工作室档案仍叫「内置战棋内容」，UUID 仍为 `2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a`。迁移只变更内置媒体的字节来源，不改素材 ID、存档关联，也不重发既有地图版本。

## 哪些文件迁走了

[内置档案素材目录](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/)保存通用媒体，章节地形在同一项目的 `terrain/` 下。[媒体清单](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/media_manifest.json)记录相对路径、字节长度和 SHA-256，供工作室目录、构建与完整性验证共用。

| 媒体 | 内置档案目录（种子根下） |
| --- | --- |
| 角色图集、立绘、表情、设定图 | `characters/outfit_actions/`、`characters/outfits/`、`characters/busts/`、`characters/expressions/`、`characters/turnarounds/` |
| 瞭望塔、房屋图集与变体 | `buildings/` |
| 标题、营地、战斗舞台背景和遮罩 | `bg/` |
| 道具、装备、技能、状态图标 | `ui/items/`、`ui/equipment/`、`ui/skills/`、`ui/status/` |
| 配乐、环境、配音和游戏音效 | `audio/bgm/`、`audio/ambience/`、`audio/voice/`、`audio/sfx/`（通用 UI 音效除外） |

历史工作树缺失的 11 张装备图标从 `2cfbedb6` 的父提交恢复原始字节，直接放入种子目录，不在旧路径落副本。字体、通用 UI 组件图、UI 音效、编辑器预览与注册表/几何/配方 JSON 等不随档案迁移。发布库与本地同步缓存中按哈希保存的版本字节不受本次迁移影响。

## 原生地块和地图装饰

[项目 content/tiles/](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/tiles/) 保存地块材质、植物、树木、装饰与动物动作。游戏保留原来的 `res://tiles/…` 路径作为素材标识，由 `SeedContentResolver.load_texture()` 按需解码并复用。职业静态图位于 `content/tiles/heroes/<职业ID>/static.png`，没有角色动画图集时按需加载。切图脚本 `tools/slice_profession_sheets.py` 默认在该档案下输出贴图和制作清单。

同名 PNG 与 WebP 并存时，原生渲染优先 PNG，工作室按原有 ID 使用 WebP。地图快照按指纹选择版本。构建边车包时自动收录这些贴图。切图清单只用于制作。

## 章节地形

前三章的 41 张 PNG 原图与工作室的同名 WebP 并排放在 `terrain/`。保留 `res://assets/tiles/ch01/ch01_ash_mud.png` 等旧来源标识。游戏按地形 ID 加载并缓存贴图，有快照时校验指纹，仅有 ID 时优先 WebP。普通地图与流式地图使用相同规则。

构建脚本自动将 `ch01_ash_mud.png`、`ch12a_dark_slate_cliff.webp` 等章节地形打入 `seed_content.pck` 的 `res://archive_content/terrain/`，不收录地图参考图目录。

## 工作室与游戏如何读取

- 「内置战棋内容 → 素材」同时提供四类可摆放素材与只读「内置媒体」。两者是独立目录；已发布版本继续从对应版本的内容寻址库读取。
- 启动播种向同一个固定档案补齐 11 项地皮和战棋编辑器 `tiles/{trees,plants,decorations}` 的 68 项植物或装饰。地皮 PNG 是 Godot 内置地块的派生图，与地图参考图一起存放在[内置档案 terrain/](../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/terrain/)；植物读取同一档案的 `content/tiles/`。条目通过 `terrain_*`、`plant_*` 稳定 ID 入库，不覆盖用户版本，不修改现有地图或发布。
- 在地图工作区选「素材摆放」后，地皮写入 `tile_overrides`（仅覆盖外观；通行和地形加成仍由原生地形决定），植物写入 `props`。新发布会按地图引用收录素材快照和字节，玩家无需连回工作室浏览贴图。
- 开发模式下，工作室位于 Godot 工程 `game/` 的同级目录。客户端通过 `FileAccess` 读取 `../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/` 中的素材字节，按格式解码图像或音频。旧 `res://assets/…` 可作为兼容标识。旧建筑来源标识（含 `res://tactics-studio/…` 历史前缀）仍经过 SHA-256 校验，字节不匹配时使用占位。
- `STUDIO_SEED_CONTENT` 可为工作室服务（播种和内置媒体目录）指定其他种子根；它不改变 Godot 源码模式使用的仓库路径。

## 正式分发

[构建脚本](../tools/build_player_pack.py)生成 `Tactics_player.pck` 和 `seed_content.pck`（`--seed-only` 只生成边车）。边车收录清单列出的媒体及清单本身，从项目素材目录读取原始字节，使用 `res://archive_content/` 作为包内路径和旧地图来源标识。构建会用独立 Godot 工程挂载并检查每项的长度和哈希。把边车放到 Windows 玩家可执行文件旁，由[挂载器](../game/scripts/studio/seed_content_pack.gd)自动加载。已有玩家包升级时应同时更新客户端和边车。

```bash
godot --headless --path game --script res://tools/export_studio_terrain.gd -- --check
python3 tools/run_contracts.py --test asset_entity_migration seed_pack_export
python3 tools/build_player_pack.py --godot /path/to/godot
npm --prefix game-archive test
npm --prefix game-archive run build
node tools/seed_content_e2e_driver.mjs
```
