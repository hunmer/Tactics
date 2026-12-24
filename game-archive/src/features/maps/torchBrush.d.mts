import type { BattlefieldDocument } from "./shared"

export interface TorchLightSettings {
  light_style?: number
  light_energy: number
  light_color: string
  light_range: number
}

export interface MapTorch extends TorchLightSettings {
  x: number
  y: number
}

export declare const LIGHT_STYLES: readonly { name: string; color: string; level: number }[]
export declare const LIGHT_LEVELS: readonly { label: string; light_energy: number; light_range: number }[]
export declare function lightPreset(style: number): TorchLightSettings
export declare const DEFAULT_TORCH_LIGHT: Readonly<TorchLightSettings>
export declare function readMapTorches(document: BattlefieldDocument | null): MapTorch[]
export declare function setMapTorch(document: BattlefieldDocument, x: number, y: number, settings: TorchLightSettings | null): BattlefieldDocument
