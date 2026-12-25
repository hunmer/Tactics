# 从确认稿到 Godot

命令从 Tactics 根目录执行。当前名单来自 `tools/import_workshop_outfits.py` 中 `PLUGIN` 指向的 `cast.json`，含 `best_friend` 共 16 个唯一 ID，与 `game/assets/character_art_registry.json` 的角色集合一致。换角色按 ID 核对，新增动作或变更人数时同时调整导入器和校验规格。

## 分层与复查

1. 以已确认的 64px 透明帧条为准。常规角色在同级工程 `sprite-action-studio/outputs/<id>/`，用 `layers_batch_03/keys.json`、`plan.json` 记录动作键、源目录、格子对应的原帧号。重做时比对本批 `source.png` 与新帧条，过期批次重新准备，保留未改动作。挚友的原图按 `keys.json` 分目录取。
2. Gemini 每张最多三个正式动作，长动作可两条一组。16 帧按 8+8 排，10 帧可按 5+5 排，保留空格，最近邻放大供识别。最多并行三个标签页，按角色 ID、批号区分输入和下载。先检查一批的细节再放量。失败只重试对应批次。用户指定 Gemini 时不可用本地估算结果冒充 Gemini。
3. 用分割结果判定归属，颜色和透明度从源图取。脸、耳、头发归 `head`，衣领、躯干、手臂、手、鞋和披风归 `outfit`。同坐标输出，两层可见像素互斥，每帧两层均非空，服装上叠头部后 RGBA 与原帧完全相同。再检查发梢、领口、举手遮脸、背面、横卧及跨角色试穿。像素可还原仍可能分错层。
4. 右前奔跑两层逐帧水平镜像得到左前，帧序不变。常规角色原图为 `<id>_64.png`，对应 `layers_batch_03/release/{atlas.json,head.png,outfit.png}`。图集 1024×2048，每格 64×64，每行 16 格，32 行共 274 有效帧。挚友保留 `release/<动作键>/{head.png,outfit.png}`，由 `stage_friend()` 按 hero 的动作键和行号临时拼装，不能直接套用旧行序。

## 根据过期位置选入口

先对照正式帧条、插件 `cast/<id>/workshop/original.png` 对应行和游戏合成帧。插件与游戏同时过期时，两者一致也无法证明采用了新选稿。全量写入前备份插件目录、运行时图层和对应索引，保留已有本地改动。旧武器轨道从现有 WebP 和原索引读取，不能预先清空。

- **已确认的完整分层包 → 插件和游戏**。运行下方第一条命令。它校验全名单，写入插件 `workshop.json`、各角色原图、头部、服装、领口补片和锚点，随后调用第二条命令对应的逻辑。只看到 `Verified` 仍需等进程成功结束。
- **插件已正确，只有游戏过期**。仅运行第二条。无需再生成或拆层。两条命令选一条，均为全量更新。只授权单角色或仅插件时，在隔离副本生成并仅发布指定范围，检查共享索引差异。

```sh
uv run --with pillow --with numpy "tools/import_workshop_outfits.py"
uv run --with pillow --with numpy "tools/import_outfits.py"
```

游戏更新范围包括项目 content 下的 `characters/outfits/`、`characters/story_cast/`、`media_manifest.json`，以及 `game/data/outfit_frames.json`、角色注册表和资源库 `library.json`。核对 12 套职业装和 256 单位锚点。工坊 32 行后另有剑、巨剑、斧、匕首四条兼容攻击，各 16 帧，不计入 274 帧。六列兼容图的背面步行仅使用前三格，斜向段按 4、8、6、7 分配。分层待机直接播六帧，不能越界读到奔跑。

## 只读验收

```sh
GODOT_BIN="${GODOT_BIN:-/Applications/Godot.app/Contents/MacOS/Godot}"
"$GODOT_BIN" --headless --path "game" --script "$PWD/.agents/skills/character-sprite-actions/scripts/verify_workshop.gd"
python3 "tools/run_contracts.py" --test free_character_sheet character_sheet weapon_equip --no-warmup
```

要求脚本正常退出并打印 `角色=16 帧=4384 差异=0`，三项契约全部通过。脚本检查游戏实际合成的基础外观与插件原图，另用契约检查兼容图、职业装、方向和武器。若失败，按角色、动作、从零开始的帧号查源图、行号、锚点、图层路径和缓存。若运行中的游戏仍显示旧图，先重启游戏并核对实际内容包、角色 ID、职业换装和自定义素材覆盖。需要画面验证时按项目 `godot-debug` 流程执行。报告区分逐帧校验、契约和实际画面检查。
