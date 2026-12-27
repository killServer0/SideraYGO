# Linux 离屏录像转换

官方 QQ 机器人按需启动独立进程，转换一个双人 YRP1 或 YRP2 文件。工具不监听端口，不需要显示器或声音设备。对局还原沿用 `EngineService`、`SideraEngine`、固定的 ocgcore 和 Lua。画面使用原版 `Main.qml` 的视频布局、对局模型和 `FrameClock`。音效由 `DuelAudio` 按原速离线混音。

## 调用

```sh
"$HOME/sidera-replay/current/bin/sidera-replay" \
    --input "$job/input.yrp" --output "$job/video.mp4" --speed 1.5
```

调用方为每个任务新建私有目录，传绝对路径。输入为 2 MiB 以内的普通文件，输出必须不存在。固定从先攻视角按 1.5 倍播放全部可还原步骤，不加载聊天和网络头像。原录像若在对局结束前停录，只转换已记录部分。退出码 0 表示文件已完整交付，其他退出码表示未成功。标准输出仅含步数、帧数和倍速。

- MP4 使用 H.264 yuv420p、1280×720、30 fps 和 48 kHz 双声道 AAC。根据完整时长估算码率，超限后可重新压缩完整画面。超过 28,000,000 字节或无法在码率下限内保留整段时失败，不截断。
- 同一版本最多转换一局，忙时立即返回非零。调用方负责排队、用户范围、文件下载、发送和清理任务目录。对启动器发送 TERM 可取消，外层超时应大于 1,140 秒，并预留清理时间。独立进程组由调用方建立，最后可整组强制结束。
- 只信任部署端已校验的卡库和脚本。启动器使用干净环境，渲染子进程受 Linux Landlock、seccomp、文件大小、地址空间和 CPU 时间限制。仅工作目录可写，禁用网络和本机服务连接。没有隔离能力时拒绝转换。不要将用户附件解包为脚本、配置或资源。
- 本工具不替换桌面客户端、日常包、Windows 安装包或资源管理器，不自行更新。实际小窗渲染质量与 Windows 的原生图形后端可能有差异。

## 独立构建

目标为 Linux x86-64，要求 Landlock ABI 3 或更高，且支持 seccomp 过滤及 /proc。验证环境使用 Ubuntu 24.04、GCC 13、CMake 3.31、Ninja、Qt 6.8.3、Python 3.12 和系统 FFmpeg 6.1（含 libx264 和 AAC）。使用部署机现有的 libarchive、zstd 和中文字体。CMake 最低 3.24。构建机需要对应开发头文件、Qt 私有头文件、OpenGL 开发文件和链接库。

从干净提交检出 ocgcore 子模块，按 [项目固定版本](../tools/windows/prepare-dependencies.ps1) 校验并准备同一份 lua/src、sqlite3/sqlite3.h、miniaudio/miniaudio.c 及头文件。Qt Linux SDK 使用官方 qtbase、qtdeclarative、qtsvg、qtimageformats 和 ICU，校验各归档后解到同一独立目录，ICU 动态库放在 SDK 的 lib 下。不要向系统目录安装或覆盖 Qt。

```sh
# 在仓库根目录执行。qt 是 SDK 根，dest 为新建候选目录。
cmake -S tools/linux-replay -B build/linux-replay -G Ninja \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$qt" -DCMAKE_INSTALL_PREFIX="$dest"
nice -n 12 cmake --build build/linux-replay --parallel 2
cmake --install build/linux-replay
mkdir -p "$dest/qt/lib" "$dest/qt/plugins"
cp -a "$qt"/lib/libQt6*.so* "$qt"/lib/libicu*.so.* "$dest/qt/lib/"
cp -a "$qt"/qml "$dest/qt/"
cp -a "$qt"/plugins/{platforms,imageformats,iconengines,sqldrivers} "$dest/qt/plugins/"
```

构建时也可将头文件和链接库单独解到开发目录，并将其前缀加入 `CMAKE_PREFIX_PATH`。缺少 libOpenGL.so.0 时将对应发行版运行库放入候选 qt/lib。用 `ldd` 检查安装后的 render、SideraEngine.exe 和 Qt 插件。SideraEngine.exe 在这里是 Linux ELF 文件，沿用共享模型固定的同目录查找名称。运行机须提供 /usr/bin/python3 和 /usr/bin/ffmpeg。

## 资源与部署

使用通过 Sidera 校验的公开快照。按 manifest.sha256 核对各文件，只放正式卡库、strings.conf、lflist.conf、脚本、卡图、WAV 音效和扩展卡库、脚本、卡图、历史脚本。保留对应清单。不要复制玩家数据、配置、头像、牌表、录像或整份客户端目录。

```text
<版本>/
  bin/                 sidera-replay、isolate、render、SideraEngine.exe
  qt/                  lib、plugins、qml
  resources/
    active.json
    versions/<snapshot>/
    super-pre/<superPreSnapshot>/expansions/
    replay-scripts/<replaySnapshot>/expansions/script/
```

active.json 只包含上述三个清单的 SHA-256 目录名和 version、superPreVersion。资源位置与桌面客户端一致，供正式、超先行和历史回放脚本匹配。资源变更也需在新版本目录内验证，禁止在线改写使用中的资源。

用合成录像验证候选，检查 YRP1 的费用和连锁、压缩 YRP2 的第二回合终局及聊天排除、完整解码、音效、异常输入、输出保护和取消清理。带 `--events` 时还要验证只有内置事件流可以还原的样本。

```sh
python3 -I -B tools/linux-replay/verify.py "$dest/bin/sidera-replay" --events
```

独立目录使用 `~/sidera-replay/releases/<提交号>`，验证通过后再原子切换 `current` 符号链接。切换前核对并记录原指向，回滚时原子切回旧目标。首次部署没有旧目标时，先撤销调用方入口，再核对并移除本次创建的链接。保留运行中的版本直到对应进程退出。版本目录不存机器人配置或任何真实消息。
