import { Input } from "@/components/ui/input"

type Zone = [number, number, number, number]

export function ZoneFields({ zone, onChange }: { zone: Zone; onChange: (next: Zone) => void }) {
  function update(index: number, value: number) {
    const next: Zone = [...zone]
    next[index] = Math.max(0, Math.trunc(value))
    // 地图面板立即校验。拖动任一边越过对侧时，收拢到单行或单列。
    if (index < 2) next[index + 2] = Math.max(next[index + 2], next[index])
    else next[index - 2] = Math.min(next[index - 2], next[index])
    onChange(next)
  }
  return (
    <div className="grid grid-cols-4 gap-2">
      {["左 X", "上 Y", "右 X", "下 Y"].map((label, i) => (
        <label key={label} className="grid gap-1 text-xs">
          {label}
          <Input type="number" min={0} value={zone[i]} onChange={e => update(i, Number(e.target.value))} />
        </label>
      ))}
    </div>
  )
}

export function BossHpField({ fraction, onChange }: { fraction: number; onChange: (next: number) => void }) {
  return (
    <label className="flex items-center gap-2 text-sm">
      首领剩余 HP 不超过
      <Input className="w-20" type="number" min={1} max={99} value={Number((fraction * 100).toFixed(6))}
        onChange={e => onChange(Math.max(1, Math.min(99, Number(e.target.value))) / 100)} />
      %
    </label>
  )
}
