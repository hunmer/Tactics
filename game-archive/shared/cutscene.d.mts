export type CutsceneCell = [number, number]
export type CutsceneTarget = string | CutsceneCell
export type WeatherLevel = 1 | 2 | 3 | 4 | 5
export type CutsceneStep =
  | { op: "cinematic"; on: boolean }
  | { op: "camera"; focus: CutsceneTarget; seconds?: number }
  | { op: "follow"; actor: string | null }
  | { op: "move"; actor: string; to: CutsceneTarget; async?: boolean; run?: boolean }
  | { op: "face"; actor: string; to: CutsceneTarget }
  | { op: "say"; line?: number; text?: string; actor?: string; style?: "bubble" | "box"; gesture?: "raise_staff"; emote?: "alert" | "question" | "silence" | "anger" }
  | { op: "wait"; seconds: number }
  | { op: "join" }
  | { op: "place"; actor: string; to: CutsceneCell | null }
  | { op: "weather"; mode: "clear"; level?: never }
  | { op: "weather"; mode: "rain" | "snow" | "fog" | "sandstorm"; level?: WeatherLevel }
export type CutsceneOp = CutsceneStep["op"]
export type WeatherMode = Extract<CutsceneStep, { op: "weather" }>["mode"]
export interface Cutscene {
  id: string
  title?: string
  trigger?: "manual" | "on_enter" | "story"
  captions?: { chapter: string; scene: string }
  cast?: Record<string, string>
  steps: CutsceneStep[]
}
export interface CutsceneProblem { message: string; path: string }
export const CUTSCENE_OPS: readonly CutsceneOp[]
export const CUTSCENE_TRIGGERS: readonly ("manual" | "on_enter" | "story")[]
export const CUTSCENE_WEATHERS: readonly WeatherMode[]
export function supportsWeatherLevel(mode: unknown): mode is Exclude<WeatherMode, "clear">
export function weatherLevelError(mode: unknown, level: unknown): string | null
export const CUTSCENE_STYLES: readonly ("bubble" | "box")[]
export const LEADER_REF: "@leader"
export const NARRATOR_REF: "narrator"
export const MAX_CUTSCENES: number
export const MAX_STEPS: number
export const MAX_TEXT: number
export const MAX_REF: number
export const MAX_SECONDS: number
export function cutscenesProblem(value: unknown): CutsceneProblem | null
export function cutsceneProblem(cutscene: unknown): CutsceneProblem | null
export function stepProblem(step: unknown, hasCaptions?: boolean): CutsceneProblem | null
export function cutsceneActorKeys(cutscene: unknown): string[]
export function matchCutsceneUnit<T>(units: T[], ref: string): T | null
export function missingCutsceneActors(cutscene: unknown, document: unknown): string[]
export function cutsceneTemplate(id: string, document: unknown): Cutscene
