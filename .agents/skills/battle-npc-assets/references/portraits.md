# 从兵种到战斗封面

## Midjourney 选稿

读取 ego-browser skill 并运行 `ego-browser skill`。在同一任务空间打开 Midjourney，按用户指定历史作品核对实际参数。神秘商人参考任务为 [dc13366d](https://www.midjourney.com/jobs/dc13366d-2abb-4627-a8ae-8e609221b00c?index=0)。先看角色 profile.avatar、sheet 与兵种描述，提取头盔、衣色、武器、坐骑。剧情角色可以华丽，普通士兵保持朴素、低饱和、轮廓易读。参考现有选稿页的完整英文提示词，替换兵种细节。

```text
A rank and file [troop, clothing, weapon and mount]. Full body, single understated background NPC for a medieval tactical RPG, neutral three-quarter view at rest, practical standard issue equipment, restrained silhouette, head to feet centered against a plain pale warm grey background. Dark gothic fantasy concept art, painterly digital linework, moody desaturated colors, soft directional light, anime-influenced character design with Western dark-fantasy illustration. --ar 2:3 --niji 8 --stylize 71 --chaos 8 --no text, border, scenery, magic, ornate filigree, jewelry
```

每组检查四张。用户编号从 1 起，网页 index 和下载文件后缀从 0 起。飞龙骑兵选第 4 张，任务 9b40b69e-c73a-469f-9929-e172041a45fe，后缀 _3.png。优先用指定本地原图，否则从详情页下载原图。保存 `outputs/battle_npc_portraits/<id>.png`，同步 index.html 的链接、编号和提示词。核对哈希、完整解码和纵横比。

## LibTV 输出透明设定图

用 CLI 查询 `libtv model 'Seedream 5.5'`。参考文件选 `content/characters/turnarounds/knight_officer.webp` 和 `content/characters/expressions/knight_officer.webp`。分别用 `libtv upload <唯一名称> -f <文件>` 取得原稿、版式、表情模板的 nodeKey。查找画布空位，以下变量用本次实际值。返回结果中的 newNodeKey 可接到下一节点。

```powershell
libtv node --x $x --y $y create $designName -t image --left $source --left $layout -s 'model=Seedream 5.5' -s modeType=image2image -s ratio=21:9 -s quality=3K -s background=transparent --prompt $designPrompt -r
libtv download -n $designName -o $work --watermark false
libtv node --x $nextX --y $y create $faceName -t image --left $designKey --left $faceLayout -s 'model=Seedream 5.5' -s modeType=image2image -s ratio=4:3 -s quality=3K -s background=transparent --prompt $facePrompt -r
libtv download -n $faceName -o $work --watermark false
```

按账号实际会员状态选择 watermark 参数。先验收设定图再生成表情。引用顺序与提示词图号一致。

> 图 1 是人物身份、服装和色彩依据，图 2 只参考排版与日式暗黑战棋细腻勾线。保留【识别特征】。骑兵下马单独画骑手。透明横幅左侧占约 36%，一张头顶至大腿上部的大半身像，朝画面左前方，露出脸，面甲可掀起。大腿由画布底边齐平切断，底部零空隙。手臂收拢，双手放在腹前，肩甲、肘、手套、手指完整，两侧透明留白。右侧为同一人等高的正面、朝左纯侧面、背面全身站姿，头脚完整，保留作战装备。四个人物之间有透明间隔，无地影、文字和特效。

> 只画图 1 左侧人物的头肩表情，五官、盔甲、发型、朝向一致。套用图 2 的等宽四列三行透明方格，脸居中，肩甲贴每格底边，无串格无文字无边框。逐行依次为平静、微笑、大笑、自信；低落、痛苦、愤怒、坚定；震惊、警觉、害羞、慌张。

## 切图、挂接

按实际透明通道分隔人物。先分离左侧主体，排除邻格武器和游离像素，再用 FFmpeg 等工具切分和等比缩放。每次重新测量，别沿用飞龙的横坐标。查看透明底与深浅底预览。盔缨、肘部和指尖完整，半身 alpha 有效矩形需满足 x > 0、end.x < 宽、end.y == 高，底边应有连续主体像素。

| content/characters 下的路径 | 用途 |
|---|---|
| turnarounds/<id>.webp | 3136×1344 设定图，profile.turnaround |
| busts/<id>.webp | 等比高约 1344，行动卡封面，直接按 assetId 查找 |
| <id>/avatar.webp | 512×512，取露面头肩，profile.avatar |
| expressions/<id>.webp | 2048×1536，profile.expressions.sheet |
| <id>/expressions/<key>.webp | 512×512 单格，profile.expressions[key] 加中文 label |

表情按行优先使用 `neutral smile happy smirk sad cry angry stern shock alert shy flustered`。剧情字幕读网格，工作室对话引用 `<id>#expression:angry` 等单格。保留原有 sheet.webp 战场动作。

对照 `game/tests/wyvern_portrait_contract.gd` 用真实地图的 asset_id 构造运行时 assetId，检查 SrpgBattleAdapter.unit_hud_model、turn_card.tscn、SrpgAssets.portrait(false)、StudioDialogueOverlay.resolve_portrait 及对话视图实际纹理。当前 `profession_visual.gd` 和 `srpg_assets.gd` 的独立立绘查找仅覆盖 unit_ 前缀；新增 npc_ 战斗立绘时连同查找规则和测试一起核实。
