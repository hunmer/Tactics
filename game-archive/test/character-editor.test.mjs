import assert from "node:assert/strict"
import { readFileSync } from "node:fs"
import test from "node:test"
import { createElement } from "react"
import { renderToStaticMarkup } from "react-dom/server"
import { createServer } from "vite"

test("换装角色保留动画和换装页，逐帧预览只包含原生动作有效帧", async () => {
  const vite = await createServer({
    server: { middlewareMode: true, hmr: false, watch: null },
    optimizeDeps: { noDiscovery: true, include: [] },
    appType: "custom",
  })
  try {
    const { CharacterAssetEditor } = await vite.ssrLoadModule("/src/features/assets/editor/CharacterAssetEditor.tsx")
    const project = "2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
    const { CharacterFramesPreview } = await vite.ssrLoadModule("/src/features/assets/previews/CharacterFramesPreview.tsx")
    const { outfitFrameIndices } = await vite.ssrLoadModule("/src/features/assets/editor/OutfitTab.tsx")
    const library = JSON.parse(readFileSync(`game_data/assets/${project}/library.json`, "utf8"))
    const form = library.assets.find(asset => asset.id === "char_emperor")
    const editor = renderToStaticMarkup(createElement(CharacterAssetEditor, { controller: { projectId: project, form, profileUrl: () => null } }))
    assert.match(editor, />换装</)
    assert.match(editor, />动画</)
    const frames = renderToStaticMarkup(createElement(CharacterFramesPreview, {
      form, hasImage: true, blobUrl: "blob:emperor", indices: outfitFrameIndices,
    }))
    assert.equal(frames.match(/aria-label="选择第 /g)?.length, 338)
    assert.ok(frames.includes("选择第 575 帧"))
    assert.ok(!frames.includes("选择第 6 帧"))
  } finally {
    await vite.close()
  }
})
