import { fileURLToPath } from "node:url"

export function defaultDatabasePath() {
  return fileURLToPath(new URL("../game_data/projects.json", import.meta.url))
}
