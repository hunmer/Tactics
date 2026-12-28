# 炸弹演出

物品 `bomb` 使用 Leira PixelFX 导出的 `explosions/grenade` 原图集，授权见 LICENSE.txt。300×200，10 列，共 127 帧，30 fps。图集自带横向运动，`grenade_fx.gd` 用采样锚点抵消位移，再按战场起点和落点重算抛物线。前 9 帧跟随角色蓄力 0.48 秒，第 9 帧离手后按原速飞行，第 49 帧（约 1.81 秒）起播放爆炸和飘字，帧号从零开始。

音效由 LibTV Seed Audio 1.5 的 Sound-Effect 生成，画布 `9c8a12c135964116b78c37f8bb8b150d`。游戏文件在 `assets/audio/sfx/tactics/grenade_*.ogg`，均为单次播放，走 Effects 总线。

| 节点 | 帧 | 处理 |
| --- | ---: | --- |
| fuse · a-JLW7oOHHaF | 0 | 1.45 秒起淡出，1.62 秒截断，-5 dB |
| throw · a-ATMm1rbJkG | 9 | -2 dB |
| blast · a-6egNWFlsGV | 49 | +1 dB |
