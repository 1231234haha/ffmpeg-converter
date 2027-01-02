# FFmpeg 转换器

**中文** | [English](#english)

> 一个给 Windows 用的轻量格式转换小工具：**纯 PowerShell + .NET 2.0，不需要 Python / .NET 4 / 任何运行库**，Win7 SP1 起就能跑。
> 支持音频 10 种、视频 5 种，内置 60 秒预览，可后台托盘运行，可联网自更新。

<p align="center">
  <img src="docs/icon/icon-256.png" width="96" alt="FFmpeg 转换器图标">
</p>

![主界面](docs/screenshot-main.png)

---

## 这是个什么东西

市面上的格式转换器，要么收费、要么带水印，要么得先装一堆运行库，还有不少在老机器（Win7、4G 内存）上直接打不开。

这个小工具想解决的就这么几件事：**装完就能用、界面干净、转换免费、老电脑也跑得动**。

- 装完双击就开——不需要 Python、不需要 .NET 4、不需要管理员权限
- 界面全部自绘，不依赖第三方控件，150% 缩放下也不发虚
- 转换全程本地完成，不上传云端；不勾「自动检查更新」就一个网络请求都不发
- 引擎用你自己机器上的 ffmpeg，没有的话程序里可以一键下载
- 关掉窗口只是收进托盘，长任务不会被打断

典型用法：把手机录音批量转成 mp3、把课件视频压小一点、给老设备转个兼容格式、从一段视频里抽音频——这些事不该为它付月费。

---

## 特性

- **开箱即用**：双击安装包，回车即装，只写当前用户目录，不需要管理员权限
- **10 种音频格式**：MP3 / AAC(M4A) / OGG / Opus / WMA / WAV 16bit / WAV 24bit / FLAC / ALAC / AIFF
- **5 种视频格式**：MP4 / MKV / MOV / WEBM / AVI，可选分辨率与画质
- **60 秒预览**：选中文件直接在窗口里看前 60 秒，不用等转换完
- **批量 + 文件夹拖放**：整个文件夹拖进窗口，自动挑出支持的音视频
- **后台运行**：点 × 收进托盘，转换继续跑；托盘右键可退出
- **引擎不绑定**：自动在 PATH、程序目录、`%LOCALAPPDATA%` 里找 ffmpeg；找不到可一键下载（三源可选）
- **自检 / 修复 / 日志报告**：一键体检，缺什么补什么，每次退出留一份会话日志
- **联网自更新**：读一个 `update.json` 就能比对版本、下载新包、原地覆盖升级并自动重启
- **32 / 64 位双版本**：两个安装包可共存，互不影响
- **省资源模式**（2.6 新增，默认开）：转换进程走「低于正常」优先级，线程默认只用一半核心；日志只留错误、进度走独立管道，边用电脑边转也不卡
- **显卡编码**（2.6 新增，默认开）：有 QSV / NVENC / AMF 就交给显卡（同一段 30 秒 720p 实测：CPU 时间 16.2 秒 → 8.5 秒，四核占用率 76% → 40%）；显卡不可用或中途失败会自动回 CPU 重试

| 安装界面 | 安装完成 |
|---|---|
| ![安装](docs/screenshot-installer.png) | ![完成](docs/screenshot-install-done.png) |

| 设置 | 软件更新 |
|---|---|
| ![设置](docs/screenshot-settings.png) | ![更新](docs/screenshot-update.png) |

---

## 下载安装

到 [Releases](../../releases) 下载对应位数的安装包：

| 文件 | 适用 |
|---|---|
| `FFmpegConverter-Setup-x64.exe` | Win7 64 位 / Win8 / Win10 / Win11（绝大多数电脑） |
| `FFmpegConverter-Setup-x86.exe` | 32 位系统，或需要 32 位 PowerShell 的场合 |

系统要求：**Windows 7 SP1 及以上**，自带 PowerShell 2.0 即可，无需额外运行库。

装完桌面上会有图标；开始菜单里是一个文件夹（主程序 / 使用说明 / 卸载）。
第一次打开会自动弹出「使用指南」。

> 不想安装？把 `src\` 里的 `转换器.ps1`、`启动转换器.bat`、`卸载.ps1.in`（重命名为 `卸载.ps1`）拷到一个文件夹，双击 `启动转换器.bat` 就是绿色版。

---

## 支持的格式

**音频**：mp3 / m4a(aac) / ogg(vorbis) / opus / wma / wav(pcm_s16le) / wav(pcm_s24le) / flac / m4a(alac) / aiff
**视频**：mp4(h264+aac) / mkv(h264+aac) / mov(h264+aac) / webm(vp9+opus) / avi(mpeg4+mp3)

音质、采样率、声道可单独指定；视频可选 2160p…360p 与画质档位；默认保留原标签/元数据。

> WEBM 走 `libvpx-vp9`，所以引擎必须是带 libvpx 的构建（gyan.dev / BtbN 全量包都带）。

---

## 软件更新（默认不联网）

「更新源」已经预填成本仓库最新 Release 的 `update.json`，只要点一下「检查更新」（设置窗口或托盘右键）就会比对版本；没勾「启动时自动检查」就绝不会主动联网。

也可以自己填别的源，三种都认：

1. `update.json` 的网址（推荐）
2. 某个安装包的直链
3. 共享文件夹 / 本地文件夹

```json
{
  "version": "2.6",
  "url": "https://github.com/1231234haha/ffmpeg-converter/releases/download/v2.6/FFmpegConverter-Setup-x64.exe",
  "url64": "https://github.com/1231234haha/ffmpeg-converter/releases/download/v2.6/FFmpegConverter-Setup-x64.exe",
  "url32": "https://github.com/1231234haha/ffmpeg-converter/releases/download/v2.6/FFmpegConverter-Setup-x86.exe",
  "notes": "修复若干小问题",
  "sha256_64": "可选，64 位包的 sha256",
  "sha256_32": "可选，32 位包的 sha256"
}
```

点「检查更新」或托盘右键「检查软件更新」→ 比版本 → 下载（带进度、可取消、失败自动换 curl 通道）→ 静默覆盖安装 → 自动重开。
`url64` / `url32` 会按当前位数自动挑，只写 `url` 也行。校验值按当前位数读 `sha256_64` / `sha256_32`（只写一个 `sha256` 也认），不一致直接丢弃。

也可以关掉联网：更新源留空即可，此时程序不发任何网络请求（引擎也是本机找）。

命令行：

```bat
:: 启动后直接检查更新
powershell -File "%LOCALAPPDATA%\Programs\FFmpeg转换器\转换器.ps1" -Update

:: 静默覆盖安装并自动启动（适合批量推送）
FFmpegConverter-Setup-x64.exe /S /D=C:\Tools\FFmpeg转换器 /R
```

---

## 从源码构建

只需要 Windows 自带的 .NET Framework（csc.exe），**不用装 Visual Studio、不用 NuGet**：

```powershell
git clone https://github.com/1231234haha/ffmpeg-converter.git
cd ffmpeg-converter
powershell -ExecutionPolicy Bypass -File build\build.ps1
```

产物在 `dist\`：

```
dist\FFmpegConverter-Setup-x64.exe
dist\FFmpegConverter-Setup-x86.exe
```

自定义输出目录：`-OutDir D:\out`。

发版（改版本号 + 构建 + 生成 update.json + 算 sha256）：

```powershell
powershell -ExecutionPolicy Bypass -File build\release.ps1 -Version 2.6 -BaseUrl https://github.com/1231234haha/ffmpeg-converter/releases/download/v2.6
```

也可以直接用 GitHub Actions：推一个 `v*` 标签，`.github/workflows/build.yml` 会自动构建两个 exe 并附加到 Release。

---

## 项目结构

```
.
├─ src/
│  ├─ Setup.cs          # 安装器（C#，内嵌下面几个文件作为一个 exe）
│  ├─ 转换器.ps1        # 主程序（PowerShell + WinForms 自绘 UI）
│  ├─ 转换器.ico        # 多分辨率应用图标（16/20/24/32/40/48/64/128/256）
│  ├─ 启动转换器.bat    # 绿色版启动入口
│  ├─ 使用说明.txt      # 随程序安装的说明
│  └─ 卸载.ps1.in       # 卸载脚本模板
├─ build/
│  ├─ build.ps1         # 构建两个安装包
│  ├─ make-icon.ps1     # 重新生成多分辨率图标
│  └─ release.ps1       # 发版：改版本号 + 构建 + 生成 update.json
├─ docs/
│  ├─ icon/             # 各尺寸图标预览 PNG
│  └─ 截图与 update.json 示例
└─ dist/                # 构建产物（不入库）
```

### 实现要点

- **UI 全部自绘**：圆角卡片、自绘按钮与进度条，`AutoScaleMode=None` + 手动按 DPI 缩放，150% 缩放下不发虚
- **兼容性**：目标 .NET 2.0 / C# 2 语法（`System.Management` 找进程、WinForms NotifyIcon），Win7 原生可跑
- **安装器**：单文件 exe，内嵌 `转换器.ps1` 等资源；检测已装版本（含相同版本）→ 弹窗问「覆盖升级 / 覆盖安装」；覆盖前自动关掉运行中的实例
- **自更新**：版本号写在 exe 的文件版本里（`2.6.0.0`），主程序用 `FileVersionInfo` 读取比对
- **省资源**：`-loglevel error -nostats` 关掉每帧刷屏，进度走 `-progress pipe:1` 由主程序自己解析；线程配额、低于正常优先级、显卡编码探测（真空跑 0.2 秒确认可用，8 秒超时）都在主程序里，失败自动回 CPU

---

## 常见问题

**双击没反应？**
用 `启动转换器.bat` 跑一次看报错；Win7 上若提示脚本被禁止：

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
```

**提示"没有找到 FFmpeg"？**
点「自检 · 修复」→「一键修复」；或点「FFmpeg 引擎」下载（国内镜像 / gyan.dev / BtbN 三选一）。

**能商用吗？**
本项目代码是 MIT；它调用的 FFmpeg 由你自己安装，FFmpeg 的许可以其官方说明为准（LGPL/GPL，取决于构建）。

---

## 许可

[MIT](LICENSE) © FFmpeg 转换器 contributors

本项目与 FFmpeg 官方无隶属关系，仅调用用户本机已安装的 ffmpeg 可执行文件。

---

## 声明

本项目**全部代码与文档**——包括 `src\Setup.cs`（安装器）、`src\转换器.ps1`（主程序）、`build\` 下的构建与发版脚本、`.github\workflows\build.yml`、`使用说明.txt` 以及本 README——均由**豆包 AI 智能生成**；作者负责提出需求、逐项验收测试与发布。

看懂这一条再往下用：代码是 AI 写的，作者对"跑起来对不对"负责，不对"每一行怎么来的"负责。发现 bug、想加功能，欢迎提 Issue 或 PR——MIT 协议，随便改、随便分发。

---

## English

> A lightweight audio/video converter for Windows: **pure PowerShell + .NET 2.0, no Python, no .NET 4, no runtime to install**. Runs on Windows 7 SP1 and later.
> 10 audio formats, 5 video formats, built-in 60-second preview, tray background mode, and online self-update.

### What it is

Most converters are paid, watermarked, bundled with installers, or simply refuse to launch on old machines. This one only tries to do four things: **install and run, clean UI, free conversion, works on old hardware**.

- Double-click and it opens — no Python, no .NET 4, no admin rights
- Fully self-drawn UI, sharp at 150% DPI scaling
- Everything converts locally; zero network requests unless you enable update checks
- Uses the ffmpeg on your machine, or downloads one from inside the app
- Closing the window only hides it to the tray; long jobs keep running

### Features

- **Ready out of the box**: single installer, per-user install, no admin needed
- **10 audio formats**: MP3 / AAC(M4A) / OGG / Opus / WMA / WAV 16-bit / WAV 24-bit / FLAC / ALAC / AIFF
- **5 video formats**: MP4 / MKV / MOV / WEBM / AVI, with resolution and quality presets
- **60-second preview**: watch the first minute of a file before converting
- **Batch + folder drag & drop**
- **Background tray mode** with completion notifications
- **Engine-agnostic**: finds ffmpeg in PATH, the app folder, or `%LOCALAPPDATA%`
- **Self-check / repair / log report**
- **Online self-update** via a single `update.json`
- **32-bit and 64-bit builds** that can coexist
- **Low-resource mode** (new in 2.6, on by default): below-normal process priority, half the cores by default, error-only logging and a separate progress pipe — converting no longer makes the machine stutter
- **Hardware encoding** (new in 2.6, on by default): uses QSV / NVENC / AMF when available (measured on the same 30 s 720p clip: CPU time 16.2 s → 8.5 s, four-core load 76% → 40%), with automatic CPU fallback if the GPU encoder is missing or fails

### Download

Grab the build that matches your system from [Releases](../../releases):

| File | For |
|---|---|
| `FFmpegConverter-Setup-x64.exe` | Win7 64-bit / Win8 / Win10 / Win11 (most PCs) |
| `FFmpegConverter-Setup-x86.exe` | 32-bit systems, or when 32-bit PowerShell is required |

Requires **Windows 7 SP1+** and the built-in PowerShell 2.0.

### Build from source

Only the .NET Framework compiler that ships with Windows (`csc.exe`) is needed:

```powershell
git clone https://github.com/1231234haha/ffmpeg-converter.git
cd ffmpeg-converter
powershell -ExecutionPolicy Bypass -File build\build.ps1
```

Output goes to `dist\FFmpegConverter-Setup-x64.exe` and `dist\FFmpegConverter-Setup-x86.exe`.

### License

[MIT](LICENSE) © FFmpeg 转换器 contributors. Not affiliated with the FFmpeg project; it only calls the ffmpeg binary already present on your machine.

### Statement

**All code and documentation in this project** — `src\Setup.cs` (installer), `src\转换器.ps1` (main app), the scripts under `build\`, `.github\workflows\build.yml`, `使用说明.txt`, and this README — were **generated by Doubao AI**. The author defined the requirements, reviewed and tested each item, and published the releases.

In short: the code is AI-written; the author is accountable for whether it works, not for how every line came to be. Bug reports and pull requests are welcome — MIT licensed, fork and redistribute freely.
