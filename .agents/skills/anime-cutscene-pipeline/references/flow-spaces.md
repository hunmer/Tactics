# Flow Spaces 视频分镜 API

## 先读项目

保持「视频分镜」应用打开。优先使用已连接的 `execute_miniapp_tool`，参数为 `miniapp_id="video_storyboard"`、`toolName`、`params`。也可从仓库根目录用下面的 HTTP 示例。令牌由运行环境提供，示例变量名为 `FLOW_SPACES_TOKEN`。不要将令牌写入仓库、日志或交付文件。

```python
import json, os, urllib.request

base = os.getenv("FLOW_SPACES_URL", "http://127.0.0.1:3110").rstrip("/") + "/api/"
headers = {"Authorization": "Bearer " + os.environ["FLOW_SPACES_TOKEN"],
           "Content-Type": "application/json"}

def request(route, data=None):
    payload = None if data is None else json.dumps(data).encode()
    req = urllib.request.Request(base + route, data=payload, headers=headers)
    with urllib.request.urlopen(req, timeout=60) as response:
        return json.load(response)

def call(tool, **params):
    reply = request("plugins/%40flow-spaces%2Fbuiltin/tools/execute", {
        "name": "execute_miniapp_tool",
        "args": {"miniapp_id": "video_storyboard", "toolName": tool, "params": params}})
    if not reply.get("success"):
        raise RuntimeError(reply.get("error"))
    return reply["result"]

tools = request("mini-apps/video_storyboard/tools")["tools"]
print([t["name"] for t in tools])
board = call("get_storyboard")
print(board["title"], board["boardId"], board["total"])
for number, clip in enumerate(board["clips"], 1):
    print(number, clip["id"], clip["start"], clip["duration"],
          clip.get("sourceId"), clip.get("videoPrompt", {}).get("assetIds"))
```

- 以在线工具的 `inputSchema` 为准。导出的指南可能落后于已安装版本。仅因旧文档未列出上传工具，不要切换到 Computer Use。
- 核对项目标题、`boardId`、时间、字幕和前后镜头。显示序号会变，`clip.id` 可能是 UUID。不要把第 06 段推断为 C06。项目不符时用 `list_projects` 定位，按需 `open_project`，重新读取 `editor`。
- 看 `assets`、`jobs` 和目标 `videoPrompt`。确认上一段尾帧确实符合要求再复用。查看 `models.videoDurations` 与实际模型限制，拆段后计算总时长和后续偏移。

## 导入和编辑

对已存在的素材直接用 ID。新文件应位于服务端电脑，使用绝对路径。单文件调用 `call("import_assets", editor=editor, path=path)["assetId"]`。批量传 `paths`，按返回的 `assets` 顺序取各项 `assetId`，核对文件名和类型。导入不会自动绑定。

以下示例接续上面的 Python 环境。先提供已核实的 `target_id`、新尾帧绝对路径 `path` 和完整视频提示词 `prompt`。适用于承接上一段尾帧、保留本段时长与原预览、已有双帧的片段。若只换图，沿用原提示词。

```python
current = call("get_storyboard")
assert current["boardId"] == board["boardId"]
editor = current["editor"]
clips = current["clips"]
i = next(i for i, c in enumerate(clips) if c["id"] == target_id)
assert i > 0
previous = clips[i-1]["videoPrompt"]
assert previous["mode"] == "frames2video" and len(previous["assetIds"]) == 2
start = previous["assetIds"][1]
end = call("import_assets", editor=editor, path=path)["assetId"]
refs = [start, end]
edit = {"action": "update", "clipId": target_id,
        "videoPrompt": {"mode": "frames2video", "assetIds": refs, "prompt": prompt}}
call("edit_timeline", editor=editor, edits=[edit])
after = call("get_storyboard")
assert after["boardId"] == board["boardId"]
saved = next(c for c in after["clips"] if c["id"] == target_id)
assert saved["videoPrompt"]["assetIds"] == refs
assert saved["videoPrompt"]["prompt"] == prompt
assert saved.get("sourceId") == clips[i].get("sourceId")
```

- `sourceId` 控制时间线播放画面。默认保留已有视频。需要用新首帧占位时在提交前设 `edit["sourceId"] = start` 并相应修改回读断言。保留旧素材。双帧模式按首、尾顺序传 ID，移除过期的 `@[素材ID]` 标记，避免带回旧引用。
- 将一段拆成两段时，同一次 `edit_timeline` 先更新原段，再以 `action="insert"`、`position=i+2` 插入下一段（位置从 1 开始）。两段分别传 `[A,B]` 和 `[B,C]`。新段显式设置预览、分辨率、字幕和生成参数，复制原模型、画幅、质量、原声配置。片段 `duration` 是数字，`videoPrompt.duration` 是秒数字符串。回读新 ID、共用帧、起止时间、总时长、字幕和未改片段。项目备注如包含旧时间表，仅更新对应内容。
- 只有请求生成视频时才调用 `generate_video`，传当前 `editor` 和目标 `clipIds`。已有 MJ 参考帧时保持 `withImages=false`。通过 `get_storyboard` 核对任务与实际输出，提交成功不代表成片完成。

## 故障处理

401 检查服务端令牌。编辑器未响应时确认应用打开并重新读取。导入、编辑或生成超时后先核对素材、时间线和任务，确认未生效再重试。无法确认时停止重复写入，报告具体状态。在线确实缺少导入能力时保留本地文件，按需使用 JSON 交接或应用上传。
