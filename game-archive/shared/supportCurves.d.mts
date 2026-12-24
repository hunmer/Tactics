export function curveRoutes(nodes: { id: string; position: { x: number; y: number } }[], edges: { source: string; target: string }[]): {
  sourceHandle: string; targetHandle: string; data: { path: string; x: number; y: number }
}[]
