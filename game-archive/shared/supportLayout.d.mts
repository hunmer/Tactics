export const cardWidth: number
export const cardHeight: number
export function supportLayout(nodes: { id: string; group: string }[], edges: { source: string; target: string }[]): Map<string, { x: number; y: number }>
export function horizontal(a: { x: number; y: number }, b: { x: number; y: number }): boolean
export function blocked(a: { x: number; y: number }, b: { x: number; y: number }, p: { x: number; y: number }): boolean
