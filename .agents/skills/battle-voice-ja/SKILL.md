---
name: battle-voice-ja
description: 生成或重切 Tactics 日语战斗九声和七句反应，用原声参考、实际停顿与试听校对，检查档案 OGG、对白及 Godot 图鉴。
---

# 日语战斗配音

先按用户范围选择角色与阶段。清单只读。已有合辑跳过生成，付费任务仅按要求提交，未指定替换的音频保留。Python 3.9+、FFmpeg，从仓库根执行。

## 盘点与验收

```powershell
$V = '.agents/skills/battle-voice-ja/scripts/voice.py'
$role = 'char_hero'
python3 $V verify $role
python3 $V --pack reactions verify $role
```

省略角色查全部。默认核对当前 OGG、媒体指纹、档案来源、图鉴路径与 reactions 对白槽。`--legacy-wav` 只适用于保留旧录音清单与 blob 的工作区。图鉴播放与自动触发分开验收，按需跑 `python3 tools/run_contracts.py --test battle_voice`。

用 [角色登记](../../../game/assets/character_art_registry.json) 中的 class_id 选阵容，按 ID 关联档案，人物口吻见 [角色设定](../../../story/04_characters.md)。gen/audio/character_samples/manifest.json 记录项目、画布、角色节点及样本槽，核对 profile.voices 的现用参考。同名、旧 sample 与 sample_2 不可混用。旧 veteran 归 char_knight_officer，旧 demon 保留 legacy/demon，不能绑定帝国君主。未知归属保留原件。

## 生成

沿用 libtv-cli。核对画布和参考节点，核实样本实际音频。原 WAV 和转码后 OGG 的哈希应分别核对。若需补录参考，先按授权生成一句无伴奏日语独白，登记到空闲样本槽。

```powershell
# 设置画布 $canvas、样本节点 $ref、唯一录次 $name 和新工作目录 $work
$prompt = python3 $V prompt $role
if ($LASTEXITCODE) { throw '台词或样本错误' }
libtv node create $name -p $canvas -t audio -s scene=Text-to-Speech -s 'model=Seed Audio 1.5' `
  -s language=ja -s force_instrumental=0 -s expression=自然 --left $ref --prompt ($prompt -join "`n")
libtv node $name -p $canvas
```

一人一条，串行建节点。核对 audioList 和顺序只含正确参考。先试一人，用查询得到的节点键执行 `libtv node $node -p $canvas --run`，成功后按会员状态下载，保留任务 ID 和原始 WAV。中断先查旧任务。纠正一次仍无改善时保留候选并报告。

## 切分和导入

```powershell
python3 $V inspect $wav
# $cuts 为结合试听实测的八个切点，目标目录须为新目录
python3 $V split $wav "$work/clips" @cuts
```

时间标签仅提示表演，星号停顿仅做初选。日语词级转写可能漏掉短喝、哭笑和喘息。结合波形、试听检查句内停顿、漏句、串读、声线和发音。优先重录整条，避免拼接不同声线。暴击、闪避和日常短句另做七句合辑，沿用 `--pack reactions` 前缀和六个实测切点，保留原九句。

保留 cuts.json、录次与源文件。经授权导入时，按当前档案格式转 OGG，在项目 content/audio/voice/角色ID 下同步槽位和合辑，保留 sample 和旧版。更新 media_manifest.json、resources.index.json、档案 profile.voices 和实际来源。服务运行时通过素材接口读写和回读，哈希相同跳过。同步台词表与试听页。仅内置项目全员素材齐全时运行 [生成器](../../../tools/audio/gen_voice_registry.py)，再跑上方验证。对白 voice_slot 仅用于语境相符的角色反应，保留正文和情绪，避免给旁白标注。报告已导入、跳过、未试听项。
