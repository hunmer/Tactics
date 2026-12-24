import type { BattlefieldDocument } from "./shared"

export const animalNames = {
  dog: "小狗", husky: "哈士奇", fox: "狐狸", wolf: "狼", pig: "小猪", frog: "青蛙", bird: "小鸟",
  goldfish: "金鱼", blue_goldfish: "蓝金鱼", calico_goldfish: "五花金鱼", crucian_carp: "鲫鱼", salmon: "鲑鱼",
}
export type Species = keyof typeof animalNames
export type MapAnimal = { species: Species; x: number; y: number }
export const isFish = (id: Species) => id.endsWith("goldfish") || id === "crucian_carp" || id === "salmon"

export function readAnimals(doc: BattlefieldDocument | null): MapAnimal[] {
  const entries = (doc as { animals?: unknown } | null)?.animals
  return Array.isArray(entries) ? entries.filter(a => Number.isInteger(a?.x) && Number.isInteger(a.y)
    && Object.hasOwn(animalNames, a.species)) : []
}

export function setAnimal(doc: BattlefieldDocument, x: number, y: number, species: Species | null) {
  const animals = readAnimals(doc).filter(a => a.x !== x || a.y !== y)
  if (species) animals.push({ species, x, y })
  const next = { ...doc, animals: animals.length ? animals : undefined }
  return next
}

const sheets = import.meta.glob<string>("../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/tiles/animals/*/{idle,walk,swim}.png",
  { eager: true, query: "?url", import: "default" })

export function animalFrame(id: Species) {
  const action = isFish(id) ? "swim" : id === "bird" ? "walk" : "idle"
  const src = sheets[`../../../game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/content/tiles/animals/${id}/${action}.png`]
  return { src, cols: action === "idle" ? 3 : 8, rows: action === "idle" ? 3 : 1 }
}

export function animalIcon(id: Species) {
  const { src, cols, rows } = animalFrame(id)
  return { backgroundImage: `url("${src}")`, backgroundSize: `${cols * 100}% ${rows * 100}%` }
}
