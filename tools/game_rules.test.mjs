import assert from "node:assert/strict"
import { readFileSync, readdirSync } from "node:fs"
import { join } from "node:path"
import test from "node:test"
import { FIXED_PROJECT_ID, GAME_ROOT, REPO_ROOT } from "../game-archive/game-paths.mjs"
import { validateItems, validateSkills } from "../game-archive/server/project-content.mjs"
import { archiveSkillTable, conditionLabels, elementLabels, periodicKinds, skillStats,
  skillTargets, skillTypes, validateBattleSkill } from "../game-archive/shared/battle_skill.mjs"
import { areaNames } from "../game-archive/shared/skill_area.mjs"

const read = path => readFileSync(join(GAME_ROOT, path), "utf8")

// 限于两端共享的扁平字符串常量。忽略 StringName 前缀和结尾逗号，不执行脚本。
function literal(source, name) {
  const match = source.match(new RegExp("^const " + name + "\\s*:?=\\s*(\\[[^\\]]*\\]|\\{[^}]*\\})", "m"))
  assert.ok(match, "缺少常量 " + name)
  return JSON.parse(match[1].replaceAll('&"', '"').replace(/,\s*([}\]])/g, "$1"))
}

test("编辑器与 Godot 使用同一组技能类型、目标、状态、元素与范围", () => {
  const skills = read("scripts/core/skills.gd")
  const buffs = read("scripts/systems/buff_system.gd")
  assert.deepEqual(new Set(literal(skills, "KNOWN_TYPES")), new Set(Object.keys(skillTypes)))
  assert.deepEqual(new Set(literal(skills, "KNOWN_TARGET_TYPES")), new Set(Object.values(skillTargets).flat()))
  assert.deepEqual(literal(skills, "AREA_NAMES"), areaNames)
  assert.deepEqual(literal(skills, "STAT_LABELS"), skillStats)
  assert.deepEqual(literal(buffs, "CONDITIONS"), conditionLabels)
  assert.deepEqual(new Set(literal(buffs, "PERIODIC")), new Set(periodicKinds))
  assert.deepEqual(new Set(literal(buffs, "ELEMENTS")), new Set(Object.keys(elementLabels)))
})

test("内置档案的正式技能和回退表均能发布", t => {
  const path = join(REPO_ROOT, "game-archive/game_data/assets", FIXED_PROJECT_ID, "library.json")
  const library = JSON.parse(readFileSync(path, "utf8"))
  for (const asset of library.assets) {
    if (asset.kind === "skill" && asset.skillId) {
      const problem = validateBattleSkill(asset)
      assert.equal(problem, null, asset.id + " " + JSON.stringify(problem))
    }
  }
  const archive = archiveSkillTable(library)
  const fallback = JSON.parse(read("data/skills.json"))
  const items = JSON.parse(read("data/items.json"))
  if (archive) assert.deepEqual(validateSkills(archive).errors, [])
  assert.deepEqual(validateSkills(fallback).errors, [])
  assert.deepEqual(validateItems(items).errors, [])
  t.diagnostic("正式技能 " + (archive?.skills.length ?? "未建档") + "，回退技能 " + fallback.skills.length + "，物品 " + items.items.length)
})

test("未建档可回退，主动清空后禁止复活旧技能", () => {
  const draft = { assets: [{ kind: "skill", id: "draft" }] }
  assert.equal(archiveSkillTable(draft), null)
  const empty = archiveSkillTable({ ...draft, settings: { battleSkills: true } })
  assert.deepEqual(empty, { skills: [], defaultSkill: "" })
  assert.ok(validateSkills(empty).ok)
  assert.ok(!validateSkills({ ...empty, defaultSkill: "fireball" }).ok)
})

function checkUiLayer(source, path) {
  const code = source.replace(/#.*|"""[\s\S]*?"""|'''[\s\S]*?'''|"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*'/g,
    token => token.startsWith("#") ? "" : '""')
  const call = code.match(/\b(?:BattleActionResolver|CombatSystem|SkillSystem|ItemSystem)\s*\.\s*\w+\s*\(/)
  if (call) assert.fail(path + " 的界面应消费模型，发现直接调用结算系统 " + call[0])
  if (path.startsWith("components/")) {
    const style = code.match(/\b(?:StyleBox(?:Flat|Texture)\.new\(|Color\s*\(\s*(?:""|[.\d]))/)
    if (style) assert.fail(path + " 的通用组件应复用主题，发现 " + style[0])
  }
}

test("通用组件复用主题，战棋视图不直接调用结算系统", () => {
  for (const root of ["components", "srpg"]) {
    for (const file of readdirSync(join(GAME_ROOT, "ui", root), { recursive: true })) {
      if (file.endsWith(".gd")) checkUiLayer(read(join("ui", root, file)), root + "/" + file)
    }
  }
  checkUiLayer('var tint = Color(Palette.TEXT_DIM, 0.5) # CombatSystem.preview()', "components/example.gd")
  assert.throws(() => checkUiLayer('var tint = Color("ffaa00")', "components/example.gd"), /主题/)
  assert.throws(() => checkUiLayer("return SkillSystem.execute(u, targets, id)", "srpg/example.gd"), /结算/)
})

function uniqueNames(scene, file) {
  const names = new Set()
  for (const block of scene.split(/(?=^\[)/m)) {
    if (!block.startsWith("[node ") || !/^unique_name_in_owner\s*=\s*true\s*$/m.test(block)) continue
    const name = block.match(/^\[node [^\r\n]*?\bname="([^"]+)"/)?.[1]
    assert.ok(name && !names.has(name), file + " 唯一名缺失或重复 %" + name)
    names.add(name)
  }
  return names
}

// 只跟踪同一函数内直接实例化的变量。跨函数传参、间接工厂和动态路径交给 Godot 契约。
function checkBindings(source, layouts, file) {
  const bindings = new Map()
  let count = 0
  for (const [i, line] of source.split(/\r?\n/).entries()) {
    if (/^(?:static\s+)?func\b/.test(line)) bindings.clear()
    const code = line.replace(/(?:^|\s)#.*$/, "")
    const assign = code.match(/^\s*(?:var\s+)?(\w+)\s*(?::[\w ]*)?=(?!=)\s*(.*)/)
    if (assign) {
      const scene = assign[2].match(/^preload\(["']res:\/\/ui\/layouts\/([^"']+\.tscn)["']\)\.instantiate\(\)/)
      if (scene) bindings.set(assign[1], scene[1])
      else bindings.delete(assign[1])
    }
    for (const [, variable, name] of code.matchAll(/\b(\w+)\.get_node\(["']%(\w+)["']\)/g)) {
      const scene = bindings.get(variable)
      if (!scene) continue
      assert.ok(layouts.get(scene)?.has(name), file + ":" + (i + 1) + " " + scene + " 缺少唯一节点 %" + name)
      count++
    }
  }
  return count
}

test("固定布局文件名与脚本中的唯一名绑定", t => {
  const layouts = new Map()
  for (const file of readdirSync(join(GAME_ROOT, "ui/layouts"))) {
    if (!file.endsWith(".tscn")) continue
    assert.match(file, /^[a-z][a-z0-9]*(?:_[a-z0-9]+)*\.tscn$/)
    layouts.set(file, uniqueNames(read("ui/layouts/" + file), file))
  }
  let checked = 0
  for (const root of ["scripts", "ui"]) {
    for (const path of readdirSync(join(GAME_ROOT, root), { recursive: true })) {
      if (!path.endsWith(".gd")) continue
      const source = read(join(root, path))
      if (source.includes("res://ui/layouts/")) checked += checkBindings(source, layouts, join(root, path))
    }
  }
  assert.ok(checked > 0, "找不到固定布局引用")
  t.diagnostic(layouts.size + " 个布局，检查 " + checked + " 处直接绑定")
})

test("丢失唯一标记、局部改名、同场景重名都报错，跨函数同名变量和动态项不误报", () => {
  const scene = '[node name="Confirm" type="Button" parent="."]\nunique_name_in_owner = true\n'
  const source = 'var view := preload("res://ui/layouts/form.tscn").instantiate()\nview.get_node("%Confirm")'
  const check = (text, layout) => checkBindings(text, new Map([["form.tscn", uniqueNames(layout, "form")]]), "form.gd")
  assert.equal(check(source + '\nview.get_node("%Item" + key)\nfunc other(view):\n\tview.get_node("%X")', scene), 1)
  assert.throws(() => check(source, scene.replace("true", "false")), /form.gd:2.*%Confirm/)
  assert.throws(() => check(source.replace("Confirm", "Save"), scene), /%Save/)
  assert.throws(() => check(source, scene + scene), /重复 %Confirm/)
})
