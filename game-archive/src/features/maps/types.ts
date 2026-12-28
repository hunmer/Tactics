import type { DocumentPropRef } from "./useDocumentProjections"

export type UnitSide = "playerUnits" | "enemyUnits" | "npcUnits"

export interface MapMeta {
  released?: boolean
  hasPortals?: boolean
  mapType?: "battle" | "scene"
  indoor?: boolean
  storyStage?: boolean
  documentId?: string
  id: string
  name: string
  revision: number
  updatedAt: string
  /** 等距缩略图 data URI；服务端无法渲染时为 null（显示占位）。 */
  thumbnail: string | null
}

export interface MapRecord {
  id: string
  revision: number
  updatedAt: string
  document: unknown
}

export interface SharedFailure {
  message: string
  path?: string
}

export interface UnitView {
  side: UnitSide
  index: number
  x: number
  y: number
  classId?: string
  name?: string
  level?: number
  characterId?: string
  assetId?: string
  /** 固定对话组 id（unit.dialogue_id）；缺省 = 自动匹配。 */
  dialogueId?: string
  resistances?: Record<string, number>
  immunities?: string[]
  ai?: "hunt" | "guard" | "hold" | "support"
  guard_radius?: number
  isBoss: boolean
}

export interface CanvasBuildingFootprint {
  /** 已旋转的局部格，随实例移动。 */
  offsets?: [number, number][]
  instanceId?: string
  locked?: boolean
  x: number
  y: number
  w: number
  h: number
}

export interface BuildingFocusRequest {
  instanceId: string
}

export interface BuildingMoveFootprint {
  cells: ReadonlySet<string>
  valid: boolean
}

export type OpenBuildingActions = (instanceId: string, clientX: number, clientY: number) => void

export type SceneryTarget = { kind: "building"; instanceId: string } | { kind: "plant"; plant: DocumentPropRef }

export interface CanvasPlant {
  x: number
  y: number
  assetId?: string
  documentProp?: DocumentPropRef
}

/** 网格/单位列表里定位一个单位的坐标（阵营 + 列表序号）。 */
export interface UnitSelection {
  side: UnitSide
  index: number
}

export interface VictoryView {
  defeat?: {
    protect?: string[]
    turn_limit?: number
    escape?: { zone: [number, number, number, number]; label?: string; units?: string[]; start_turn?: number; min_units?: number }
  }
  type: string
  fraction?: number
  min_units?: number
  hold_turns?: number
  full_duration?: boolean
  require_defeated?: string
  or_defeat?: string
  rout_fraction?: number
  zone?: [number, number, number, number]
  unit?: string
  label?: string
  turns?: number
  cell?: [number, number]
  editable: boolean
  hasRaw: boolean
}

export type EditorTool =
  | "select"
  | "terrain"
  | "fill"
  | "pick"
  | "height-raise"
  | "height-lower"
  | "animal"
  | "asset"
  | "erase"
  | "move"

export type GridShape = "rows" | "map-array" | "map-string" | "unknown"
