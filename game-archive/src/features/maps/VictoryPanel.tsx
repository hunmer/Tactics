import type { ReactNode } from "react"
import { cn } from "@/lib/utils"
import { Button } from "@/components/ui/button"
import { Input } from "@/components/ui/input"
import { sideLabel, unitLabel } from "./documentView"
import type { VictoryPlan } from "./shared"
import type { UnitView, VictoryView } from "./types"
import { BossHpField, ZoneFields } from "./MissionFields"

type Defeat = NonNullable<VictoryView["defeat"]>

interface VictoryPanelProps {
  victory: VictoryView
  bosses: UnitView[]
  seizing: boolean
  onChange: (victory: VictoryPlan) => void
  onDefeatChange: (defeat: Defeat) => void
  onToggleSeize: () => void
  onRequestSwitchFromBoss: () => void
  /** 嵌入对话框时置 true：去掉自带卡片外壳与标题（由 DialogHeader 承担）。 */
  embedded?: boolean
}

export function VictoryPanel({ victory, bosses, seizing, onChange, onDefeatChange, onToggleSeize, onRequestSwitchFromBoss, embedded = false }: VictoryPanelProps) {
  const defeat = victory.defeat ?? {}
  const escape = defeat.escape
  const zonePlan = { type: "reach_zone" as const, zone: victory.zone ?? [0, 0, 0, 0], unit: victory.unit, label: victory.label }
  return (
    <section
      aria-labelledby={embedded ? undefined : "victory-heading"}
      className={embedded ? "grid gap-2" : "rounded-lg border bg-card p-4"}
    >
      {!embedded && <h3 id="victory-heading" className="text-sm font-semibold">胜利条件</h3>}

      {!victory.editable ? (
        <div className={embedded ? "grid gap-2 rounded-md border bg-accent/40 p-3" : "mt-3 grid gap-2 rounded-md border bg-accent/40 p-3"}>
          <p className="text-sm">
            击败首领（defeat_boss）
          </p>
          <p className="text-xs text-muted-foreground">
            首领依赖（{bosses.length} 名敌方 is_boss 单位）：
          </p>
          {bosses.length === 0 ? (
            <p className="text-xs text-destructive">未找到首领单位——原文档可能不满足“恰好一名首领”的规则。</p>
          ) : (
            <ul className="grid gap-0.5">
              {bosses.map((boss) => (
                <li key={`${boss.index}`} className="text-xs">
                  {sideLabel(boss.side)}「{unitLabel(boss)}」({boss.x},{boss.y})
                </li>
              ))}
            </ul>
          )}
          {bosses.length === 1 && (
            <Button type="button" variant="outline" size="sm" onClick={() => onChange({ type: "boss_hp", fraction: 0.5 })}>
              改为首领半血败退
            </Button>
          )}
          <Button type="button" variant="outline" size="sm" className="mt-1 w-fit" onClick={onRequestSwitchFromBoss}>
            切换为常规胜利条件…
          </Button>
        </div>
      ) : (
        <div className="grid gap-2">
          {!embedded && <p className="text-xs text-muted-foreground">设置玩家达成何种条件即胜利。</p>}
          <div role="radiogroup" aria-label="胜利条件类型" className="grid gap-1.5">
            <VictoryOption
              label="歼灭全敌（rout）"
              description="击破敌方所有在场单位。"
              checked={victory.type === "rout"}
              onCheck={() => onChange({ type: "rout" })}
            />
            <VictoryOption
              label="坚守回合（defend_turns）"
              description="玩家存活到指定回合即胜利。"
              checked={victory.type === "defend_turns"}
              onCheck={() => onChange({ type: "defend_turns", turns: victory.turns ?? 5 })}
            >
              {victory.type === "defend_turns" && (
                <label className="mt-1.5 flex items-center gap-2 pl-6 text-sm">
                  坚守回合数
                  <Input
                    type="number"
                    min={1}
                    max={99}
                    value={victory.turns ?? 1}
                    onChange={(event) =>
                      onChange({ type: "defend_turns", turns: Math.max(1, Number(event.target.value) || 1) })
                    }
                    className="w-20"
                    aria-label="坚守回合数"
                  />
                </label>
              )}
            </VictoryOption>
            <VictoryOption
              label="抵达区域（reach_zone）"
              description="指定角色或任一我方单位行动后进入矩形区域即胜，包含边界。"
              checked={victory.type === "reach_zone"}
              onCheck={() => onChange({ type: "reach_zone", zone: [0, 0, 0, 0] })}
            >
              {victory.type === "reach_zone" && (
                <div className="mt-2 grid gap-2 pl-6">
                  <ZoneFields zone={zonePlan.zone} onChange={zone => onChange({ ...zonePlan, zone })} />
                  <Input placeholder="区域名称" aria-label="区域名称" value={victory.label ?? ""}
                    onChange={e => onChange({ ...zonePlan, label: e.target.value })} />
                  <Input placeholder="指定角色，留空为任意我军" aria-label="指定抵达角色" value={victory.unit ?? ""}
                    onChange={e => onChange({ ...zonePlan, unit: e.target.value || undefined })} />
                </div>
              )}
            </VictoryOption>
            <VictoryOption
              label="击退首领（boss_hp）"
              description="需要唯一敌方首领，生命值降至指定比例即胜。"
              checked={victory.type === "boss_hp"}
              onCheck={() => onChange({ type: "boss_hp", fraction: victory.fraction ?? 0.5 })}
            >
              {victory.type === "boss_hp" && (
                <div className="mt-2 pl-6">
                  <BossHpField fraction={victory.fraction ?? 0.5} onChange={fraction => onChange({ type: "boss_hp", fraction })} />
                </div>
              )}
            </VictoryOption>
            <VictoryOption
              label="夺取目标格（seize）"
              description="将任意玩家单位移动到指定格子并停留至回合结束。"
              checked={victory.type === "seize"}
              onCheck={() =>
                onChange({ type: "seize", cell: victory.cell ?? [0, 0] })
              }
            >
              {victory.type === "seize" && (
                <div className="mt-1.5 flex flex-wrap items-center gap-2 pl-6">
                  <p className="text-sm">
                    目标格：
                    <span className="font-mono text-xs">
                      {victory.cell ? `(${victory.cell[0]}, ${victory.cell[1]})` : "未设置"}
                    </span>
                  </p>
                  <Button
                    type="button"
                    variant={seizing ? "default" : "outline"}
                    size="sm"
                    aria-pressed={seizing}
                    onClick={onToggleSeize}
                  >
                    {seizing ? "取消选择（Esc）" : "在网格上选择目标格"}
                  </Button>
                  <label className="flex w-full items-center gap-2 text-sm">
                    目标名称
                    <Input
                      className="min-w-0 flex-1"
                      value={victory.label ?? ""}
                      placeholder="留空显示坐标"
                      onChange={(event) => onChange({ type: "seize", cell: victory.cell ?? [0, 0], label: event.target.value })}
                    />
                  </label>
                  {seizing && (
                    <p className="w-full text-xs text-muted-foreground" role="status">
                      点击网格中任意格子设为夺取目标。
                    </p>
                  )}
                </div>
              )}
            </VictoryOption>
          </div>
        </div>
      )}
      {victory.type === "defend_turns" && (
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={Boolean(victory.full_duration)}
            onChange={e => onChange({ type: "defend_turns", turns: victory.turns ?? 1, full_duration: e.target.checked })} />
          全歼后仍需守满回合
        </label>
      )}
      {victory.type === "defeat_boss" && (
        <label className="flex items-center justify-between text-sm">
          或歼敌比例（%）
          <Input type="number" min={1} max={99} className="w-24" placeholder="不启用"
            value={victory.rout_fraction ? Math.round(victory.rout_fraction * 100) : ""}
            onChange={e => onChange({ type: "defeat_boss", rout_fraction: Number(e.target.value) / 100 || undefined })} />
        </label>
      )}
      {victory.type === "reach_zone" && (
        <>
          {!victory.unit && <CountField label="同时抵达人数" value={victory.min_units}
            onChange={min_units => onChange({ ...zonePlan, min_units })} />}
          <CountField label="连续占领回合" value={victory.hold_turns} placeholder="即时"
            onChange={hold_turns => onChange({ ...zonePlan, hold_turns })} />
          <TargetField label="或击败指定敌军" value={victory.or_defeat}
            onChange={or_defeat => onChange({ ...zonePlan, or_defeat })} />
        </>
      )}
      {(victory.type === "reach_zone" || victory.type === "defeat_boss") && (
        <TargetField label="必须击败的敌军" value={victory.require_defeated}
          onChange={require_defeated => onChange(victory.type === "defeat_boss"
            ? { type: "defeat_boss", require_defeated } : { ...zonePlan, require_defeated })} />
      )}
      <fieldset className="grid gap-2 rounded-md border p-3 text-sm">
        <legend className="px-1 font-medium">附加失败条件</legend>
        <NameList label="保护对象（任一阵亡即失败）" names={defeat.protect}
          onChange={protect => onDefeatChange({ ...defeat, protect })} />
        <label className="flex items-center justify-between">
          回合上限
          <Input type="number" min={1} placeholder="不限" className="w-24" value={defeat.turn_limit ?? ""}
            onChange={e => onDefeatChange({ ...defeat, turn_limit: Number(e.target.value) || undefined })} />
        </label>
        <label className="flex items-center gap-2">
          <input type="checkbox" checked={Boolean(escape)}
            onChange={e => onDefeatChange({ ...defeat, escape: e.target.checked ? { zone: [0, 0, 0, 0] } : undefined })} />
          敌军进入下列区域即失败
        </label>
        {escape && (
          <>
            <ZoneFields zone={escape.zone} onChange={zone => onDefeatChange({ ...defeat, escape: { ...escape, zone } })} />
            <Input placeholder="区域名称" aria-label="敌方目标区域名称" value={escape.label ?? ""}
              onChange={e => onDefeatChange({ ...defeat, escape: { ...escape, label: e.target.value } })} />
            <NameList label="撤离车队（留空为任意敌军）" names={escape.units}
              onChange={units => onDefeatChange({ ...defeat, escape: { ...escape, units, start_turn: units && escape.start_turn } })} />
            <CountField label="同时闯入人数" value={escape.min_units}
              onChange={min_units => onDefeatChange({ ...defeat, escape: { ...escape, min_units } })} />
            {escape.units && (
              <label className="flex items-center justify-between">
                车队出发回合
                <Input type="number" min={1} className="w-24" value={escape.start_turn ?? 1}
                  onChange={e => onDefeatChange({ ...defeat, escape: { ...escape, start_turn: Number(e.target.value) || 1 } })} />
              </label>
            )}
          </>
        )}
      </fieldset>
    </section>
  )
}

function CountField({ label, value, onChange, placeholder = "1" }: {
  label: string; value?: number; onChange: (next?: number) => void; placeholder?: string
}) {
  return (
    <label className="flex items-center justify-between gap-2 text-sm">
      {label}
      <Input type="number" min={1} className="w-24" placeholder={placeholder} value={value ?? ""}
        onChange={e => onChange(Number(e.target.value) || undefined)} />
    </label>
  )
}

function TargetField({ label, value, onChange }: { label: string; value?: string; onChange: (next?: string) => void }) {
  return (
    <label className="grid gap-1 text-sm">
      {label}
      <Input key={value} defaultValue={value} placeholder="输入唯一敌军名称，留空取消"
        onBlur={e => { if (e.target.value.trim() !== (value ?? "")) onChange(e.target.value.trim() || undefined) }} />
    </label>
  )
}

function NameList({ label, names, onChange }: { label: string; names?: string[]; onChange: (next?: string[]) => void }) {
  return (
    <label className="grid gap-1">
      {label}
      <Input key={names?.join("、")} defaultValue={names?.join("、")} placeholder="多个名称用顿号分隔"
        onBlur={e => {
          const values = e.target.value.split(/[、,，]/).map(s => s.trim()).filter(Boolean)
          if (values.join("、") !== (names ?? []).join("、")) onChange(values.length ? values : undefined)
        }} />
    </label>
  )
}

function VictoryOption({
  label,
  description,
  checked,
  onCheck,
  children,
}: {
  label: string
  description: string
  checked: boolean
  onCheck: () => void
  children?: ReactNode
}) {
  return (
    <div className={cn("rounded-md border p-2.5", checked && "border-ring/60 bg-accent/30")}>
      <label className="flex items-start gap-2 text-sm font-medium">
        <input
          type="radio"
          name="victory-type"
          checked={checked}
          onChange={onCheck}
          className="mt-0.5 size-4 accent-primary"
        />
        <span>{label}</span>
      </label>
      <p className="pl-6 text-xs text-muted-foreground">{description}</p>
      {children}
    </div>
  )
}
