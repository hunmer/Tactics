# 战斗 NPC 选稿与八方向攻击归档 · 2026-12-21

## 交接范围

用户要求收尾当前三头身批次后暂停八方向攻击。后续优先处理战斗单位待机、步行和奔跑，不主动恢复攻击选稿、拆层或接入游戏。16 位剧情角色和游戏运行时资源不在这次清理范围内。

- 工作目录为 `/Users/Zhuanz/Documents/Tactics`。工坊在同级 `sprite-action-studio`，本地扩展库在 `sprite-action-library`。
- 归档根目录为 `/Users/Zhuanz/Documents/八方向攻击素材`。先保存并校验原始资源，再移出选稿目录。
- 本地选稿入口在 `../sprite-action-studio/outputs/battle_npc/index.html`。保留原组号，允许跳号。不要用筛选后的位置推算编号。
- 原始 NPC 候选有 9 个单位、120 组。进攻共 39 组，包括每人 4 组和精灵弓手、弓弩手、圣裁司祭各一组侧面补稿。其余 81 组每人 9 组，待机 5 组、步行 2 组、奔跑 2 组。剩余两组 D/E/F 为 #52 轻装斥候和 #78 重甲卫兵的左侧待机。
- 旧图集 `unit_*/source.png` 是游戏原始参考，包含非本轮制作的旧动作，不修改。原始角色、装备、剧情和 Godot 内容包都不删除。

## 当前选稿与恢复规则

选稿页仅展示待机、步行、奔跑。打开原页时刷新，旧已选项按 `group_ids.json` 中的编号过滤。原始选稿记录由浏览器保存，复制的选稿清单只含当前有效组。新选稿页及八向总览分别在 [选稿](../../sprite-action-studio/outputs/battle_npc/index.html) 和 [预览](../../sprite-action-studio/outputs/battle_npc/directions.html)。

- 9 类为帝国重骑、圣裁枪兵、精灵弓手、轻装斥候、弓弩手、重甲卫兵、帝国重戟兵、帝国步兵、圣裁司祭。重骑保留骑乘和马匹。当前未替用户选稿，未拆层，未接入游戏。
- `battle_npc/group_ids.json` 固定 `角色ID/动作/方向 → 原编号`。`candidates.json` 记录分组、帧数和像素哈希，`directions.json` 记录按帧镜像与游戏旧行复用。81 组包含 249 个候选和 1,686 帧，和原快照剔除进攻后的记录逐条一致。
- 重建时在原选稿目录使用装有 Pillow 和 NumPy 的 Python，依次运行 `review.py`、`directions.py`、`check.py`。页面行为可用 `node "test.cjs"` 与 `node "directions.cjs"` 验证。脚本中的浏览器和依赖路径是本机路径。不要直接用本批非剧情单位调用全量剧情角色导入工具。
- 归档中 `battle_npc/` 为清理前完整快照，可按进攻筛选，保留原编号、生成原图、引导图、对照 GIF、分层前透明候选和脚本。共 39 组进攻、120 个版本、720 帧，含 #6 帝国重骑右后进攻补稿。归档是备份，恢复时先在副本核对，不整目录覆盖后续选稿。原工程下的相对路径和脚本依赖需在原目录结构中使用。

## 工坊八向素材

- `workshop/attack_8dir/` 保存此前的交叉直拳。8 向各 6 帧，8 fps。已有的本地工坊 `cross_punch_8dir` 分组继续保留。未改旧版朝左攻击连招。
- `workshop/combat_8dir/` 为挥砍、长枪连刺、拉弓射箭、法杖施法的工坊研究稿，暂停发布。源动作为 `machete-slash`、`spear-thrust-combo`、`archery-shot`、`staff-spell-cast`。PixelLab 默认 mannequin，每个方向独立导出。单向挥砍 24 帧，其余各 28 帧，共 864 帧。保留 `source/*.png` 和对应 JSON。按元数据的 framesList 坐标取格，不能假设所有帧横排。
- `actions.json` 中 keys 是从 0 开始的原帧序号。各向选 16 个关键帧，以每段 8 帧的两张双行红框图交给 LibTV General Image 3（1K、HIGH、透明 PNG）。上排动作参考，下排第 1 列为三头身样本，只裁下排第 2–9 列。图层调色、对齐脚底和稳定头部后输出 64×64 帧。保留手势，武器和特效独立装配。按单次攻击、10 fps 预览。
- 归档仅含本地素材与必要元数据。LibTV 远程画布未删除。预览页可以直接从归档打开，重跑生成时脚本依赖原工程相对路径以及本机画布绑定，不能直接在归档中提交生成。

## 最终验收

- [归档总览](/Users/Zhuanz/Documents/八方向攻击素材/index.html) 下可直接打开 39 组进攻候选、原始完整选稿和两批工坊预览。归档包含 `workshop/combat_8dir/combat_8dir.zip` 和 `workshop/attack_8dir/attack_8dir.zip`。
- 四类攻击共 32 条、512 帧。64 张红框回图齐全，右前长枪下半段遇模型忙，在同一节点重试成功。31 条通过工坊自动检查。左后射箭 F9 → F10 的差异为 6 像素，被脚本标为近似重复。它们对应 PixelLab 从 0 开始的第 14、18 帧，原帧像素完全相同，属于瞄准停顿。保留原图和 `archery-shot/nw/qa.txt` 的提示，未强制改成通过。暂未对武器挂点、受击时刻和游戏实机表现做验收。
- 本轮未将这 32 条登记到共享动作库，也未改动既有攻击资源。工坊输出目录保留原始工作文件，当前选稿目录已移除进攻组及对应候选。归档根的 `SHA256SUMS` 可用于复核。
