# 动作行与帧数

现用游戏图集从 [outfit_frames.json](../../../../game/data/outfit_frames.json) 按动作读取起始格和帧数。每行 16 格，行号从 0 开始。运行：

```powershell
node -e "for (const [id,[first,count]] of Object.entries(require('./game/data/outfit_frames.json').actions)) console.log(id,Math.floor(first/16),count)"
```

工坊以对应角色 atlas.json 的 row、速度和实际 strip64.png 为准。插件动作 ID 把路径分隔符换为下划线。工坊右前奔跑逐帧镜像得到左前。左前步行独立生成。best_friend 的待机与移动、战斗、附加动作分别在 uniform/、combat_1k/、combat_1k/extra/。旧站姿 A 版仅属于该角色。工坊动作与游戏保留的近战动作范围不同，详见[发布步骤](publish.md)。
