# NPC 无词战斗语音

## LibTV 录制

需要新声时运行 `libtv model 'Seed Audio 1.5'`，核实 soundEffect 对应的 scene。不同声线分别生成。替换单槽时只生成该动作的不同力度候选。示例命令使用已绑定画布，节点名唯一，watermark 根据会员状态选择。

```powershell
libtv node --x $x --y $y create $name -t audio -s 'model=Seed Audio 1.5' -s scene=Sound-Effect --prompt $prompt -r
libtv download -n $name -o $work --watermark false
ffmpeg -i $wav -af 'silencedetect=n=-37dB:d=0.11' -f null -
```

三声合辑提示词：

> 游戏录音棚，同一名成年【男/女】演员，普通士兵，声音自然克制。顺序录三个非语言短哼，每次间隔一秒静音。攻击时收腹发力，短促呼气约 0.4 秒。突然受伤，喉头压紧闭口闷哼约 0.4 秒。战败倒地，虚弱低吟向下收尾，气息逐渐消失约 1.2 秒。只有近距离纯人声干音，无台词、词语、报数、口号、歌唱、打击声、武器、风声、音乐或混响。

攻击复选提示词：

> 写实战棋普通士兵近战发力。成年【男/女】武术演员，同一人录四遍，依次为克制短哼、快速吐气、咬牙发力、开口强力吐气。每声约 0.25 到 0.45 秒，间隔一秒静音，起音果断、音高下行、收尾利落。仅人声，禁止台词、怪叫、痛呼、吸气、风声、武器、配乐和混响。

## 听辨与选稿

实际生成数量和先后会偏离提示词。静音检测只给候选边界，逐条试听确认含义，去掉可辨台词、杂响、尖叫和被截断片段。沉浸式战斗等待出手声结束才起手，避免拖尾。保留起音，首尾短淡化，比较响度，转码后再测峰值并试听。示例将 0.48 秒片段的末 45 毫秒淡出，其他长度重新算起点。

```powershell
ffmpeg -ss $start -t 0.48 -i $wav -af 'afade=t=in:d=0.006,afade=t=out:st=0.435:d=0.045,volume=-6dB' -ac 1 -ar 24000 -c:a libvorbis -q:a 6 $candidate
ffmpeg -i $candidate -af volumedetect -f null -
```

在 `outputs/npc_attack_takes/` 放候选，沿用 M、F 编号和 index.html 对照页，保留历史编号，不覆盖已选稿。M0/F0 读取当前游戏文件。用户指定“都用 F4”时两套都直接使用 `F4.ogg`，不要改音高或再次转码。当前 F4 为女兵发力复选 2 的强力吐气，长 0.48 秒。选稿编号以实际文件为准。

## 替换已有共用槽

从仓库根运行，依赖 Python、ffmpeg、ffprobe。默认只显示拟修改文件。确认属于本次用户指定范围后应用，再跑一次预览应为 changed=0。

```powershell
$script = '.agents/skills/battle-npc-assets/scripts/replace_voice.py'
$clip = 'outputs/npc_attack_takes/F4.ogg'
python $script $clip --bank both --slot attack
python $script $clip --bank both --slot attack --apply
python $script $clip --bank both --slot attack
```

- bank 取 male、female 或 both，slot 取 attack、hurt 或 death。一次替换整套声线对应的一个槽。单角色定制不要运行全局替换。
- 脚本检查 Ogg Vorbis 24 kHz 单声道、索引、原哈希或候选哈希、声线归属。写入现有音频、注册表时长、素材库与已有地图快照。单独更新试听页的当前版时长。遇到独立槽或过期快照时先核对，不要批量覆盖冲突。
- 新角色先在 profile.voices 引用对应 `content/audio/voice/unit_male/` 或 `unit_female/` 的 attack.ogg、hurt.ogg、death.ogg。优先依据角色设定和已有 sample，缺依据时说明默认选择。不要覆盖原有 sample、剧情对白。用 `tools/audio/gen_voice_registry.py` 的 unit_voices 和 unit_voice_ids 同步 `game/assets/audio/voice/voice_registry.json` 的 units、unit_voice_ids，保留 characters 和中文台词。声线归属按引用路径识别，即便两套攻击文件相同也保留各自路径。
- `game/scripts/battle/battle_sfx.gd` 通过 assetId 查 unit_、npc_，普通攻击和暴击共用 attack，受伤用 hurt，敌方致死在命中帧播 death，我方随退场播放。运行 battle_voice 契约，核对两声线的真实播放路径、文件可解码、已选稿 SHA-256 与两目标一致，并检查未改动槽。
