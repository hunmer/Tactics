# 八方向坐骑循环 · 每方向 12 帧

先选任务。做无骑手动作或改骨架用 guides。复用三头身骑姿、换皮或查遮挡用 mounted。查游戏内角色和套装用 game。三种模式都生成八方向同步 GIF 与透明 PNG 合成表，只写新的输出目录。脚本不发布素材，也不调用在线模型。

## 1. 运行与方向约定

在 Tactics 仓库根用 PowerShell 执行。Python 3.8+、Pillow 9.1+，生成骨架另需 NumPy。变量按当前机器和种子项目调整。每次重跑换新目录。

~~~powershell
$tool = '.agents/skills/mount-sprite-actions/scripts/mount_gaits.py'
$studio = 'E:/sprite-action-studio'
$work = '.tmp/gaits-v01'
$riding = 'game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/characters/riding'
python $tool guides --studio $studio --out "$work/guides"
python $tool mounted --studio $studio --out "$work/mounted"
python $tool game --riding $riding --actor hero --out "$work/game"
python $tool game --riding $riding --horse horse09 --wyvern wyvern03 --actor hero --outfit job_paladin --out "$work/skins"
~~~

逐项检查退出码。mounted 支持 --library 指定扩展动作库根、--mounts 指定包含 horse.png 和 wyvern.png 的候选目录。game 读取预备或正式 WebP，--outfit 不带 _outfit 后缀。GIF 按方位排列，正下方为正面，中心留空。PNG 每行一个方向，每列同一时刻。行、列索引均从 0 开始。

| 行 | 动作库后缀 | 角度 | 方向 | 骑乘底稿目录 |
|---|---|---|---|---|
| 0 | s | 0 | 正面向下 | front |
| 1 | se | 45 | 右前 | se |
| 2 | e | 90 | 右侧 | left 镜像 |
| 3 | ne | 135 | 右后 | ne |
| 4 | n | 180 | 背面向上 | back |
| 5 | nw | 225 | 左后 | ne 镜像 |
| 6 | w | 270 | 左侧 | left |
| 7 | sw | 315 | 左前 | se 镜像 |

裸坐骑生成器绘制 0～4 行，5～7 行来自 3、2、1。骑乘遮挡脚本以左侧为侧面母版。始终逐格左右翻转，骑手、坐骑和遮罩同步，禁止翻转整条导致时间倒序。3、4、5 行属背向。参考工坊 preview/preview.js 的 rideKey、rideStrip 和游戏 Riding.direction。

| 游戏步态 g | 骑姿动作前缀 | FPS | 用途 |
|---|---|---|---|
| 0 | ride_horse_walk | 12 | 步行、慢行、地图视角移动。骑马待机固定列 0 |
| 1 | ride_horse_run | 20 | 战马奔跑 |
| 2 | ride_wyvern_idle | 6 | 飞龙落地待机 |
| 3 | ride_wyvern_fly | 14 | 飞龙移动或跨障悬飞 |

工坊裸马另有 6 FPS 的 idle。用户要求游戏里的马也循环呼吸时，须另做骑手同步、遮罩、元数据和运行时选择，不能直接让原地战马播放 walk。检查 game/scripts/iso/unit_sprite.gd 的 _start_ride、_apply_ride_frame。

## 2. 生成裸坐骑与修改动作

guides 把工坊 scripts 下的 build_horse.py、horse_side.py、build_quad_semantic.py 和 build_wyvern.py 复制到隔离目录，执行各自的 check() 和 register()。保留分色参考、预设、三视图、八向图及 outputs/workshop 下的检查图。飞龙脚本末尾 bundle() 还要求已有 wyvern_8dir/index.html，缺它时直接执行原脚本会在打包时报错。生成不依赖该网页。只在需要 ZIP 且有真实预览页时调用 bundle()。

- 马匹用 horse_side.frame 处理侧面骨架、四肢步相和鬃尾，build_horse.draw(kind, i, d, True) 投影其余方向。保留四足触地顺序和奔跑腾空期。待机改呼吸、眨眼或摆尾时保持蹄底稳定。
- 飞龙用 build_wyvern.draw 和 wing。沿用 t = 2πi/12，让躯干升降、尾波、肘腕和翼指相位联动。待机收翼站立，飞行收腿、下扑、折翼回收。改翼幅时同时看正背向翼尖和斜后方鞍座遮挡。
- 每动作 8 条，每条 768×64，每格 64×64。输出在 resources/<骨架 ID>/strips/<动作>/<动作>-<角度>.png。骨架 ID 为 64px_quad_horse_guide 和 64px_wyvern_guide。完整一轮为马 288 格、龙 192 格。校验首尾接续、透明留边、非空和镜像。马脚本拒绝相邻重复含尾首，龙脚本要求一行 12 个不同姿势。
- 改骨架时在工作副本修改脚本并用 --studio 指向该副本重建，输出仍用新目录。对照已安装帧条和检查图。重建可能有像素差异，保留审核通过的旧稿。只做皮肤时直接用下一节骑乘底图，裸坐骑与骑乘版的大小、位置、鞍座并不相同。

## 3. 骑手、鞍座和遮挡

先看 scripts/action_library.py 的 library、relative 和工坊 config.local.json。默认扩展库为工坊同级 sprite-action-library。catalog.json 中查 64px_3h.actions 的 ride_<动物>_<动作>_<方向>。实际文件按 64px_3h/<动作 ID>/<strip 文件名> 查找，例如 ride_horse_run_ne/ride_horse_run_ne-135.png，去掉登记值里的 mounted/ 前缀。

**已有图集或缺少历史中间稿时**，先跑 mounted。读取 resources/64px_3h/mounts/{horse,wyvern}.png 与动作库 32 条骑姿，生成每个方向的 mount、rider、front、clip 帧条及每种坐骑的 768×1024 平铺换皮模板 *_skin.png。保留裁腿前的 rider。现有图集已经过翼面修补，不能再把成品当作未修补底稿重复执行旋翼。

**制作新骑姿或重做轮廓时**，在独立工坊副本中准备原始底稿。scripts/build_riding_mounts.py 的输入为 outputs/hero/mounted8/<walk|run|idle|fly>/<front|se|ne|back|left>/{mount,rider}.png。共 20 对 768×64 透明帧条。当前机器曾缺此目录，不能假设它存在。按以下顺序制作。

1. 用同动作、方向的已审骑乘格定位鞍座，替换坐骑造型，保留脚底、鞍座、躯干和翼根运动。每帧同一尺度，动作相位与列号绑定。需要生成式换皮时可把一条按行优先排为 4 列 3 行，12 格，参考图与成图同格。提示模型逐格替换毛色、甲片与鞍具，保留透明背景与留白，不画骑手和格线。按原序还原横条后检查，不能调用 16 帧脚本。
2. 从同方向骑姿得到每列骑手。跨坐骑时参照 riderAnchors，用头顶九行的水平中心和 top + 0.65 × (bottom − top) 估算锚点，对齐目标骑姿后逐帧检查。保留鞍座随步态的位移；交叉方向取整参照 rideStrip，避免镜像差一像素。远腿裁切与骑手同移，坐骑前景贴合目标坐骑。run/ne 特别读取动作库校正后的 ride_horse_run_ne-135.png，修改时同步这份来源。
3. 对照 masks、leg_gap、raised_wing。正面让马头或龙颈挡住躯干中部，保留两侧马镫。背面挡住大腿内侧。斜向裁远靴，侧向只留近腿。fly/left 的 profile_wing 与 fly/ne 的 rear_wing 会重绘近翼并扩充遮挡，换骨架后检查肩点、抬翼与下扑各帧。
4. 在完整副本配置 config.local.json 的 library 指向候选动作库，准备 scripts/action_library.py、scripts/build_riding_mounts.py 和 resources/64px_3h 父目录。运行 python <副本>/scripts/build_riding_mounts.py。它会重写马和龙两个图集。用 mounted --studio <副本> 复核新图。若改变骑手，另将对应八向帧条和 catalog.json 动作条目同步到候选动作库，构建脚本只写坐骑图集。
5. 只替换同骨架皮肤时可复用现有遮罩。按 *_skin.png 的 16 行原位换皮，逐帧检查新轮廓是否覆盖近翼、马颈和鞍具。需要改轮廓或腿位时回到上一步重制遮挡。

## 4. 图集与导入

- 工坊坐骑图集每种 768×3072，游戏 1536×6144。每种 2 步态 × 8 方向 × 3 行。格宽 S 为 64 或 128，基准 y = ((g % 2) × 8 + d) × 3S，依次为坐骑、前景遮罩、远腿遮罩。遮罩允许空帧，只用 alpha。先合成衣装和头，再扣除两种遮罩，最后叠到坐骑上。检查前景被保留、远腿不穿帮、近翼不截头。
- 骑手每层 12 列 × 32 行，行号 g × 8 + d。工坊 768×2048，游戏 1536×4096。tools/import_riding.py 要求 <来源>/<角色 ID>/release 下有 original.png、head.png、outfit.png，均为未套坐骑遮挡的骑手。头与服装 alpha 不相交，服装叠头逐字节还原 original。保持 12 列相位，避免每帧居中。新职业服装参考 import_variants，从 hero_head 每行相对首帧的头部中心与顶部位移带动坐姿。
- **入库会写正式档案**。按任务选一种命令，先确认预览插件 cast.json、目标角色与两个基础坐骑齐备。不要为了查图直接运行导入。单角色指定 ID；仅传 --mounts 而不指定角色会默认遍历整个 cast。--variants 会同时处理脚本列出的所有变体和职业装，新增 ID 还需更新列表与 Riding.LABELS。

~~~powershell
python tools/import_riding.py hero --source "$work/cast"
python tools/import_riding.py hero --mounts "$studio/resources/64px_3h/mounts"
python tools/import_riding.py --variants "$studio/resources/64px_3h/mounts/variants"
~~~

变体输入为 768×1024，职业姿势为 1024×128。游戏 game 模式导出的 1536×2048 皮肤参考不能直接传给 --variants。导入后核对 content/characters/riding、content/media_manifest.json、game/data/riding_frames.json 和插件 outfit-preview/riding.json。再跑 game 模式、riding_frames 与 battle_mount 契约；持械时加 weapon_equip。检查动作衔接、飞行握点、首尾循环和左右对称。实机录制按[运行态说明](runtime.md)选驱动，现有骑战录像不覆盖全部八方向。
