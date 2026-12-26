# Tactics 资产技能

从仓库根目录用 PowerShell 查入口和脚本，按需读取技能。生成、上传和入库遵循用户授权。

```powershell
python3 tools/agent_context.py --skills 树木
Get-ChildItem .agents/skills/*/scripts/* -File | Select-Object FullName
```

树木、植被、地形共用 [批次工具](../../tools/skill_assets.ps1)。UTF-8 CSV 每格一行，依次写参照 PNG（相对 CSV）、输出名、英文描述。文件名用新的画布节点名，输出在 CSV 旁的同名目录。示例为四棵树。

```csv
ref,name,item
refs/apple.png,oak,old oak with a wide canopy
refs/fir.png,snow_fir,snowy fir
refs/pear.png,pear,pear tree with green pears
refs/willow.png,cherry,weeping cherry in bloom
```

```powershell
./tools/skill_assets.ps1 Tree .tmp/oaks.csv Prepare
# 看 ref.png，确认本次需要生成，LibTV 已登录并绑定正确画布
./tools/skill_assets.ps1 Tree .tmp/oaks.csv Generate
# 看 raw/oaks.png，按对应技能验收，再切图
./tools/skill_assets.ps1 Tree .tmp/oaks.csv Split
```

Prepare 和 Split 仅使用本地 Python 3、Pillow 和 NumPy。已有合格整图时可直接放进 raw 对应位置，跳过 Generate。离线回归用 `python3 -m unittest tools.test_skill_assets`。
