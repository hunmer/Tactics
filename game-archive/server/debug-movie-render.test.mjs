import assert from "node:assert/strict"
import { spawn } from "node:child_process"
import { randomUUID } from "node:crypto"
import { EventEmitter } from "node:events"
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs"
import { tmpdir } from "node:os"
import { join, resolve } from "node:path"
import { PassThrough } from "node:stream"
import test from "node:test"
import { GAME_ROOT } from "../game-paths.mjs"
import { renderDebugMovie } from "./debug-movie-render.mjs"

function fixture(t, mode = "story") {
  const root = mkdtempSync(join(tmpdir(), "studio movie-"))
  t.after(() => rmSync(root, { recursive: true, force: true }))
  const directory = mkdtempSync(join(root, "studio-godot-preview-"))
  const projectId = randomUUID()
  const assetsRoot = join(root, "assets")
  mkdirSync(join(assetsRoot, projectId), { recursive: true })
  const assets = [{ kind: "text", source_file: "content/序幕.txt", sha256: "a".repeat(64) }]
  writeFileSync(join(assetsRoot, projectId, "library.json"), JSON.stringify({ assets }))
  const progress = []
  const options = { gameRoot: GAME_ROOT, godotBin: "mock-godot", projectId, assetsRoot, directory, mode,
    payload: { text: "片段 --window visible" }, onProgress: event => progress.push(event) }
  return { options, progress, directory }
}

// 走真实 Python 参数解析、帧数检查和临时文件收尾，仅替换 Godot 与 FFmpeg，不打开窗口。
const fakeTools = `
import sys
import json
from pathlib import Path
from types import SimpleNamespace
sys.path.insert(0, "tools")
import record_game as recorder
def game(args, work, options):
    assert args.window == "hidden" and args.godot == "mock-godot"
    assert options[1] == str(args.game_root.resolve()) and options[3] == "30"
    assert options[options.index("--resolution")+1] == args.resolution
    assert options[-4] == "--record-size=" + args.resolution
    assert options[options.index("--script") + 1] == "res://tools/record_studio_story.gd"
    assert options[-3] in ("story", "cutscene")
    assert Path(options[-2]) == args.output.parent / "input.json"
    assert options[-1] == "--studio-assets-root=" + str(args.output.parent)
    (work / "frames.txt").write_text("2")
    if args.audio:
        assert "--audio-driver" not in options
        assert Path(options[options.index("--write-movie")+1]) == work / "capture.avi"
        (work / "capture.avi").touch()
    else:
        assert "--write-movie" not in options
        for i in range(2):
            (work / ("%06d.jpg" % i)).touch()
def ffmpeg(command, **kwargs):
    assert kwargs["timeout"] > 0
    audio = "--audio" in sys.argv
    if command[0] == "ffprobe":
        w,h = map(int, sys.argv[sys.argv.index("--resolution")+1].split("x"))
        tracks = [{"codec_name": "h264", "width": w, "height": h, "duration": "0.066667"}]
        if audio:
            tracks.append({"codec_name": "aac", "duration": "0.066667"})
        return SimpleNamespace(stdout=json.dumps({"streams": tracks}))
    if "libx264" in command:
        assert ("-an" in command) != audio
        if audio:
            assert "0:a:0" in command and "aac" in command
            assert float(command[command.index("-t")+1]) == 2 / 30
        else:
            assert "-framerate" in command
        Path(command[-1]).write_bytes(b"mock mp4")
    else:
        assert ("0:a:0" in command) == audio
        return SimpleNamespace(stdout="frame=2")
recorder.shutil.which = lambda value: value
recorder.run_godot = game
recorder.subprocess.run = ffmpeg
recorder.main()
`

test("固定隐藏模式、脚本与帧率，输入不进入命令行，完成后只保留视频", async t => {
  for (const [mode, audio, resolution] of [
    ["story", false, "1280x800"], ["cutscene", true, "1280x800"],
    ["story", true, "1920x1080"], ["cutscene", false, "1920x1080"],
  ]) {
    const { options, progress, directory } = fixture(t, mode)
    const result = await renderDebugMovie({ ...options, audio, resolution }, (command, args, settings) => {
      assert.ok(settings.windowsHide && settings.timeout > 0 && !settings.shell)
      assert.equal(args.includes("--audio"), audio)
      assert.equal(args[args.indexOf("--resolution") + 1], resolution)
      assert.equal(args[3], "tools/record_game.py")
      assert.equal(args.includes(options.payload.text), false)
      assert.deepEqual(JSON.parse(readFileSync(join(directory, "input.json"))), options.payload)
      const source = resolve(options.assetsRoot, "../projects", options.projectId, "content/序幕.txt")
      assert.deepEqual(JSON.parse(readFileSync(join(directory, "sources.json"))), { ["a".repeat(64)]: source })
      return spawn(command, [...args.slice(0, 3), "-B", "-c", fakeTools, ...args.slice(4)], settings)
    })
    assert.deepEqual(result, { frames: 2, fps: 30 })
    assert.deepEqual(progress, [{ phase: "recording", frames: 0 }, { phase: "encoding", frames: 2 }, { phase: "verifying", frames: 2 }])
    assert.deepEqual(readdirSync(directory), ["output.mp4"])
  }
})

function fakeProcess({ code = 0, killed = false, stderr = "", stdout = "" }) {
  return () => {
    const child = Object.assign(new EventEmitter(), { stdout: new PassThrough(), stderr: new PassThrough(), killed })
    setImmediate(() => {
      child.stderr.end(stderr + "\n")
      child.stdout.end(stdout + "\n")
      child.emit("close", code)
    })
    return child
  }
}

test("错误、超时、缺失文件或解码帧数不符不能成功，诊断不泄露上传路径", async t => {
  const { options, directory } = fixture(t)
  const stdout = "STUDIO_MOVIE encoding 2\nSTUDIO_MOVIE verifying 2\nSTUDIO_MOVIE done 2"
  for (const [state, expected] of [
    [{ stderr: "ERROR: [studio-record] 未找到剧情", code: 1 }, /未找到剧情/],
    [{ stderr: "ERROR: [studio-record] 读取失败 " + directory, code: 1 }, /无法读取/],
    [{ stderr: "Hidden recording requires Windows", code: 1 }, /仅支持 Windows/],
    [{ stderr: "Install ffprobe", code: 1 }, /FFprobe/],
    [{ stderr: "Movie duration mismatch", code: 1 }, /时长/],
    [{ stderr: "Movie resolution mismatch", code: 1 }, /分辨率/],
    [{ code: 1, stdout }, /完整/], [{ killed: true }, /超时/], [{ stdout }, /视频文件/],
    [{ stdout: stdout.replace("done 2", "done 1") }, /完整/],
  ]) {
    await assert.rejects(renderDebugMovie(options, fakeProcess(state)), error =>
      expected.test(error.message) && !error.message.includes(directory))
    assert.deepEqual(readdirSync(directory), [])
  }
  await assert.rejects(renderDebugMovie({ ...options, mode: "--scene" }, assert.fail), /模式无效/)
  await assert.rejects(renderDebugMovie({ ...options, audio: "false" }, assert.fail), /参数无效/)
  await assert.rejects(renderDebugMovie({ ...options, resolution: "9000x9000" }, assert.fail), /参数无效/)
})
