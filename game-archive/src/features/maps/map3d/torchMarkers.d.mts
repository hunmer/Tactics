import type { Group, Texture } from "three"
import type { MapTorch } from "../torchBrush.mjs"

export function createTorchMarkers(
  torches: readonly MapTorch[], cols: number, rows: number, tops: ArrayLike<number>, loadSheet: () => Texture,
): { group: Group; dispose: () => void } | null
