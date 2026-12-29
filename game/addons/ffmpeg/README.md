# 剧情视频解码

使用 [EIRTeam.FFmpeg 84ea333](https://github.com/EIRTeam/EIRTeam.FFmpeg/tree/84ea333) 的 FFmpegVideoStream。工作台和桌面游戏共用 H.264 + AAC 的 MP4，保留 Godot 自带的 Theora 解码器读取旧项目。首次安装后执行一次 Godot 编辑器导入，再启动游戏。

## 依赖来源

- Windows 和 Linux x86_64 使用[上游构建](https://github.com/EIRTeam/EIRTeam.FFmpeg/releases/tag/autobuild-2026-10-07-13-22)的动态库，原始压缩包 SHA-256 为 `4bfa0e6220e92a0a229ff77701195a89fbb22dc56b8766ae40467a1a31e5fe6f`。[FFmpeg 构建脚本](https://github.com/EIRTeam/FFmpeg-Builds)。
- macOS arm64 使用 [godot-cpp 4.4.1](https://github.com/godotengine/godot-cpp/tree/godot-4.4.1-stable) 和 [FFmpeg 6.1.2 源码](https://ffmpeg.org/releases/ffmpeg-6.1.2.tar.xz)，在本机编译。编辑器和导出共用同一份 release 库。
- 扩展和 godot-cpp 的 MIT 许可见 LICENSE 和 LICENSE-godot-cpp.md。FFmpeg 动态库使用 LGPL，见 LICENSE-FFmpeg。发布时随附许可、对应源码和构建说明。

## macOS 构建参数

在 FFmpeg 源码目录执行，prefix 指向单独的安装目录。

```sh
./configure --prefix="$PWD/../ff" --disable-everything --disable-autodetect \
  --disable-programs --disable-doc --disable-network --disable-avdevice --disable-postproc \
  --enable-shared --disable-static --disable-debug --enable-decoder=h264,aac \
  --enable-parser=h264,aac --enable-demuxer=mov --enable-protocol=file \
  --enable-filter=buffer,buffersink,format,scale --install-name-dir=@loader_path
make -j8 install
```

把 godot-cpp 放在扩展源码的 gdextension_build/godot-cpp。在 gdextension_build 下执行以下命令，将 FF 指向上面的安装目录。

```sh
scons platform=macos arch=arm64 target=template_release ffmpeg_path="$FF" -j8
```

将生成的 framework 内的可执行文件复制为 macos/libgdffmpeg.dylib。按 ffmpeg.gdextension 中的主版本文件名复制 FFmpeg 动态库，保持同级存放。用 install_name_tool 将扩展的 ID 改为 @loader_path/libgdffmpeg.dylib，再对这些库签名。
