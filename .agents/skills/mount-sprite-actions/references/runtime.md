# Tactics 接入与验收

路径相对仓库根。先查当前源码与已安装素材。以下为已有骑战实现，新增坐骑先测量再定参数。

## 素材与动作

1. 从 game/scripts/studio/archive_paths.gd 查 BUILTIN_PROJECT_ID，找到 game-archive/game_data/projects/<项目 ID>/content。检查 game/data/riding_frames.json、game/scripts/characters/riding_frames.gd 的角色、LABELS、方向、动作行、LAST_FRAME 和缓存键。新坐骑要注册变体及所属类别。不要把所有非马坐骑都假定成飞龙。
2. 侧向动作输出为每格 128×128、16 格横排的无损透明 WebP。内容目录 characters/riding 下按 <动作 ID>_mount.webp、_rider.webp、_weapon.webp 存放。先在工作目录导出和检查，再复制指定文件。[八向图](gaits.md)、特殊动作总表和逐动作帧条布局不同，不能互相覆盖。
3. 工坊直接预览素体与坐骑，原图模式再叠加参考武器。实战由 Riding._special_strip 组合 special_ 坐骑皮肤、角色头、职业装和 <动作 ID>_arm.webp，武器另绘。沿用旧皮肤时先逐帧核对肩、臀、鞍座和翼根。若新动作改了躯干或坐骑姿势，须转移对应皮肤和衣装动作，不能只换手臂。确保缓存键区分角色、坐骑和动作。
4. 为持械手臂制作独立透明条。以同帧服装肩部和握点为两端，补齐肘、前臂与手套，检查原有手臂有无重影。握点从 64 格换回身体图需乘 2。非持械动作无需手臂或武器轨迹。

## 武器轨迹

- 先看 game-archive/src/features/assets/editor/WeaponEditor.tsx、game-archive/shared/weapon.mjs、内容目录 weapons/mounted.json 与 game/scripts/iso/weapon_visual.gd。保留默认徒步 action 和已有 tracks。同一武器用动作 ID 分别绑定，项目覆盖优先，缺省回退到内置轨迹。
- 每帧从参考武器里取握柄中心与尖端。原格宽 S 时，坐标乘 64/S。以向上为零度，尖端减握点得到 dx、dy，取 atan2(dx, -dy) 转角度。用握点至尖端长度除以实物图握点至尖端长度估算 scale。主轴拟合有 180° 歧义，须用枪头、剑格和连续帧校正。不要把图像中心当握点。
- 对照现有 Track 保存 16 帧 keyframes、interp、masks，并用 bake 生成 bakedFrames、validateWeapon 校验。masks 是 64 格内的整数遮挡坐标，手指压住柄，武器尖端允许伸出角色格。编辑器与运行时须一致处理左右翻转、握点、武器粗细、特效起点与命中帧。当前骑战命中索引 10，计数从 0 开始。
- 新动作同步编辑器资源匹配、名称与武器映射、导入导出、运行时 mounted_action / mounted_track、UnitSprite3D 的动作选择和命中时序。切换骑乘形态后刷新武器。测试自定义轨迹优先、切回徒步、同枪不同坐骑互不污染。
- 只有要求调整使用权限时才修改游戏规则。现有战马可剑枪，飞龙仅枪，下马恢复职业规则。查 game/scripts/core/weapons.gd、equipment.gd、背包选择、整备、商店、战斗和存档恢复。验证初始武器、强制槽位、无可用武器、换坐骑与下马，不丢背包物品。

## 攻击缩小、跳脚或脱手

固定同角色、套装、皮肤、方向与镜头。量待机、冲刺、起手、命中、收招的透明包围盒及 pixel_size。对比实际宽高乘 pixel_size，排除武器和特效影响。128 格相同仍可能有不同留白。不要用每帧包围盒强行等高，扬蹄和振翅会造成缩放抖动。

- 用侧面待机和起手、尾帧估算一段固定倍率 k。已有样本马宽 108→91，龙宽 116→75，综合头身和高度分别采用 1.25、1.4。参数在 Riding.HORSE_ATTACK_LAYOUT 与 WYVERN_ATTACK_LAYOUT。新图重新测量。
- 以格中心为原点，脚底像素取不透明包围盒下边界。Sprite3D 偏移向上为正，攻击 offset.y = (攻击底边 − 64) − (待机底边 − 64) / k。保持节点位置与世界缩放不变，收招复位。同步头顶标记、血条与特效。
- 武器与身体的世界偏移必须相等。武器 offset = 身体 offset × 身体 pixel_size / 武器 pixel_size。飞行握点跟随骑手而非地面待机。检查整段冲刺和回撤，特别看是否枪杆悬空、横向翻转两次、龙翼盖手。
- 当前 weapon_equip_contract 检查攻击首尾相对待机宽高比 0.87～1.13、落脚差小于 3 个待机像素、16 帧倍率固定、持械偏移和收招复位。新动作与新皮肤增加对应样本。录屏前确认测到新素材与新代码。

## 按改动选验收项

只做素材时执行技能脚本和逐层检查。改游戏时按 AGENTS.md 走相关契约。涉及实机或录制先读 .dsh/skills/godot-debug/SKILL.md、rules/game-recording.md。编辑器运行态遵循 MCP 激活流程。以下为仓库根目录 PowerShell 示例，按需选用。

~~~powershell
python tools/run_contracts.py --test riding_frames
python tools/run_contracts.py --test weapon_equip
python tools/run_contracts.py --test battle_mount
python tools/run_contracts.py --test equipment
Push-Location game-archive
try {
  node --test shared/weapon.test.mjs
  ./node_modules/.bin/tsc.cmd --noEmit
} finally { Pop-Location }
python tools/record_game.py .tmp/mounted-v01.mp4 --window hidden --driver res://tools/record_mounted.gd
~~~

runner 找不到引擎时显式传 --godot 和本机实际路径。逐项检查退出码与报错。实录使用未占用的新文件名。当前录制驱动只覆盖战马挥剑、战马刺枪、飞龙刺枪，新增动作先改对应演示或另建专用驱动。看完整冲刺和收招，再对照命中帧。按项目规则处理是否录制，用户已明确时不重复询问。
