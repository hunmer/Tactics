import type { StoryChapter, StoryFlow } from "../src/features/story/api"

export type MovieRouteOption = { id: string; label: string }
export type MovieRouteStep = MovieRouteOption & {
  kind: "scene" | "video"
  refId: string
  next: MovieRouteOption[]
}
export type MovieRouteGraph = {
  starts: MovieRouteOption[]
  steps: Map<string, MovieRouteStep>
  error?: string
}
export type MovieRouteChoice = { index: number; options: MovieRouteOption[] }
export type MovieRouteSelection = { route: string[]; choices: MovieRouteChoice[]; error?: string }

export function movieRouteGraph(flow: StoryFlow & { choose_ending?: boolean }, chapters?: StoryChapter[]): MovieRouteGraph
export function selectMovieRoute(graph: MovieRouteGraph, preferredIds?: readonly string[]): MovieRouteSelection
export function movieRouteError(graph: MovieRouteGraph, route: unknown): string | undefined
