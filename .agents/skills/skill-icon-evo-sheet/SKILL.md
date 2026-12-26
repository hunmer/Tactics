---
name: skill-icon-evo-sheet
description: 用 LibTV 生成 10×5 RPG 技能进化图标，支持手绘发光和像素风，切分为 128px 或 32px。含网页版提示词与技能分类。
---

# 技能进化图标

每类 5 行技能、每行从左到右 10 级。新增分类填写 [SHEETS](scripts/make_nodes.py) 的中文名、配色和五条演化描述。网页生成或只需提示词见[模板和分类表](references/web_prompts_and_skill_list.md)。歧义物件要写清整行对象，例如圆形小木盾。保留禁止文字、角标和严格行列数的提示。

从已绑定的 LibTV 目录执行，先核对参考节点 skill_ref_existing_50_sheet，替换后缀避免重名。手绘版使用 21∶9，16∶9 曾挤掉一列。

```powershell
$S = '.agents/skills/skill-icon-evo-sheet/scripts'
$O = 'tiles/generated/skill_icons/evo_sheets'
$env:EVO_SUFFIX = '_v1'
python3 "$S/make_nodes.py" fire
python3 "$S/fetch.py" skill_evo_fire_10x5_v1 --out $O
# 清点原图每行恰好 10 格，无字、无号、不切边
python3 "$S/slice.py" "$O/skill_evo_fire_10x5_v1.png" fire
```

像素版先上传规范化后的 1280×640 图，直接用手绘原图会复制不等宽列。保持每格主题一致。

```powershell
libtv upload ref_norm_fire_10x5 -t image --resource "$O/fire_sheet_10x5_128.png"
$env:PIX_REF = 'ref_norm_{key}_10x5'
$env:PIX_SUFFIX = '_p1'
python3 "$S/make_pixel.py" fire
python3 "$S/fetch.py" pixel_evo_fire_10x5_p1 --out $O
$env:PIXEL_GRID = '32'
python3 "$S/slice.py" "$O/pixel_evo_fire_10x5_p1.png" pixel_fire
Remove-Item Env:PIXEL_GRID
```

对照输出整表检查主体未被裁切、每行进化清晰且相邻等级可辨。原生像素版看 *_32px.png。
