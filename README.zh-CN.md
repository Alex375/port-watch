[English](README.md) | **简体中文**

<p align="center">
  <img src="screenshots/app_icon.png" width="128" alt="PortWatch 图标" />
</p>

<h1 align="center">PortWatch</h1>

<p align="center">
  <strong>轻量的 macOS 菜单栏应用：实时监控本机 TCP 端口，识别项目与进程，并一键结束——不打断工作流。</strong>
</p>

<p align="center">
  <a href="https://github.com/Alex375/port-watch/releases/latest"><img src="https://img.shields.io/github/v/release/Alex375/port-watch?label=Latest%20Release&color=blue" alt="最新版本"></a>
  <a href="https://github.com/Alex375/port-watch/releases/latest"><img src="https://img.shields.io/github/downloads/Alex375/port-watch/total?color=success&label=Downloads" alt="下载量"></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B%20%C2%B7%20Intel%20%2B%20Apple%20Silicon-lightgrey?logo=apple" alt="macOS 14+ · Intel + Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6.0-orange?logo=swift" alt="Swift 6.0">
  <a href="https://github.com/Alex375/port-watch/actions"><img src="https://img.shields.io/github/actions/workflow/status/Alex375/port-watch/ci.yml?branch=dev&label=CI" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Personal%20use-blue" alt="许可证"></a>
</p>

<p align="center">
  <a href="#为什么选择-portwatch">为什么</a> •
  <a href="#功能">功能</a> •
  <a href="#安装">安装</a> •
  <a href="#从源码构建">构建</a> •
  <a href="#参与贡献">贡献</a>
</p>

---

## 为什么选择 PortWatch？

还在用 `lsof -i -P | grep LISTEN` 查谁占着 `3000` 端口？PortWatch 替你持续、直观地查，还能一键结束。

> **零依赖。** 不需要 `lsof`、Python 或外部工具，只用 macOS 原生 `libproc`。

<p align="center">
  <img src="screenshots/menubar.png" alt="macOS 菜单栏里的 PortWatch" width="420" />
  <br />
  <em>常驻菜单栏——随时可见，从不挡路。</em>
</p>

- **懂来源**：按 App、项目、Docker、Homebrew、系统服务或自定义列表分组，并保留兼容的角色视图
- **角色徽章**：一眼看出前端、后端、数据库、缓存、MCP、Claude；可在右键菜单按服务手动覆盖
- **手动列表**：同一服务可共享到多个列表，支持命名列表、收起和排序
- **默认静默**：无 Dock 图标、不弹无关窗口，只在菜单栏；可选登录后静默自启
- **原生高效**：Swift 6、`@Observable`、`Sendable`；SwiftUI 承载在原生 AppKit 状态项与弹窗中
- **可靠停止**：`SIGTERM` → 轮询 → `SIGKILL` → 确认已死，失败完整报告

---

## 功能

### 端口检测

用 macOS 原生 `libproc` 实时扫描所有打开的 TCP 端口。

- 显示 **端口号 · 进程名 · PID · 命令行 · 运行时长**
- 过滤没有对应 `LISTEN` 的 `CLOSE_WAIT` / `TIME_WAIT` 客户端残留
- 合并 IPv4/IPv6 双栈监听
- 每 **10 秒** 自动刷新（可调 3–30 秒），支持手动刷新

<p align="center">
  <img src="screenshots/main_screen_zh-Hans.png" width="420" alt="按来源分组的端口：一个项目下的三个服务、Homebrew 与桌面 App" />
  <br />
  <em>按来源分组：同一项目下的多个服务合在一个列表，显示角色徽章、真实 App 图标、可收起标题与一键操作。</em>
</p>

### 智能来源分组

默认的 **按来源列表展示** 按真实出处分组，优先级如下：

| 优先级 | 方式 | 例子 |
|:---:|---|---|
| **1** | **Docker**：运行中容器暴露的宿主机端口（`docker ps`） | `:5432` 的 `Docker: tosse-db` |
| **2** | **桌面 App**：可执行文件所在 `.app`，含 App 拉起的辅助进程 | DeepSeek Harness 及其 `cloudflared` |
| **3** | **Git 根**：进程工作目录向上最近的 `.git` | `_pw_demo` 下的 `orders-api` |
| **4** | **项目清单兜底**：没有 Git 根时找最近的 `package.json`、`pnpm-workspace.yaml`、`pyproject.toml`、`Cargo.toml`、`go.mod`、`Package.swift` 或 `.xcodeproj` | 用 Homebrew Python/Node 跑的项目 |
| **5** | **Homebrew**：不属于项目的 Homebrew 服务 | `/opt/homebrew` 下的 `postgres` |
| **6** | **系统**：macOS / Unix 自带服务 | `/usr/libexec/...` |
| **7** | **其他**：确实无法归属的（永远最后） | 不认识的命令行程序 |

Homebrew 的 `Python.app` 等运行时包不算桌面 App；沿父进程归属遇到 shell 即停；隐藏的 App 配置目录不会被当作项目根。

### 角色标签

按 **可配置关键词** 匹配文件夹名、进程名和命令行，给进程打角色标签。

| 角色 | 默认关键词 |
|---|---|
| **前端 Front** | `front` · `web` · `client` · `ui` · `vite` · `webpack` · `next` · `nuxt` |
| **后端 Back** | `back` · `api` · `server` · `uvicorn` · `gunicorn` · `flask` · `django` · `express` · `fastify` |
| **数据库 DB** | `postgres` · `mysqld` · `mysql` · `mongod` · `redis-server` · `redis-sentinel` · `mongos`，以及目录名 `db`、`database` |
| **缓存 Cache** | `memcached` · `rabbitmq-server` |
| **MCP** | `mcp-server` · `mcp_server` · `fastmcp` · `modelcontextprotocol` |
| **Claude** | `claude` · `claude-code` · `@anthropic-ai/claude-code` · `anthropic-ai/claude` |

> 关键词可在 **设置 → 角色检测** 中编辑。两种视图下右键都有 **角色** 菜单，可手动指定并覆盖自动识别（按来源视图只改徽章，按角色视图决定进入哪个列表）；**恢复自动角色** 可清除覆盖。

### 列表视图与手动归属

- **按来源列表展示**（默认）：App 组显示真实应用图标；列表标题可收起（状态持久化）；同一服务属于多个列表时显示「共享」徽章。
- **按角色列表展示**：兼容上游的前端 / 后端 / 数据库 / 缓存 / MCP / Claude 列表，另有「未分类」。设置 → **端口列表分组** 可切换视图和列表排序：自动、名称 A → Z / Z → A、端口数量从多到少。
- 右键 → **归属列表** 可把运行中的服务共享到更多列表，或取消勾选移出；**恢复自动归属** 清除手动规则。规则按来源、进程、可执行文件和端口持久化，不依赖 PID。
- **新建列表…** 创建自定义列表；没有运行中成员的自定义列表不显示，但规则和列表会在服务再次监听时恢复。删除列表点标题右侧的垃圾桶按钮即可。
- 计数仍保持唯一：同一个监听在顶部总数和菜单栏徽标里只算一次。

### 进程管理

- **停止单个进程**：每行一个电源按钮。`SIGTERM` → 等 4 秒 → `SIGKILL` → 再等 2 秒 → 确认已死。Docker 行走 `docker stop <id>`，保留卷与网络。若端口在最多 3 秒复核内被新 PID 重新监听（如 launchd/Homebrew `KeepAlive` 服务），会如实报错而不是假报成功；永久停用这类服务请用 `brew services stop <名称>`。
- **停止整个列表**：标题上的电源按钮并行停止组内全部进程并逐个验证。系统、Homebrew、角色列表不提供整组停止；自定义列表或含共享服务的组需要确认并说明影响范围。
- **安全确认**：停止「其他」中的未识别进程、共享服务（含按角色视图）前会警告。
- **在浏览器打开**：一键打开 `http://localhost:端口`。
- **零静默错误**：所有失败都通过 `KillReport` 显示 PID、端口、进程名和系统错误。

### 重启（「最近停止」）

每次从 PortWatch 停止并验证成功的进程，都会保存启动信息（可执行文件、参数、环境变量、工作目录，以及适用时的 Docker 容器 ID），方便之后一键重启。

- **最近停止区域**：在运行中端口下方按项目列出快照，显示将重放的命令和捕获时间。
- **单端口重启**：点快照上的绿色 `▶`；等待端口重新监听，成功后移除该快照。
- **整组重启**：点项目标题的 `▶`，按 **数据库 → 缓存 → 后端 → MCP → 前端** 依次重启（角色间间隔 500 毫秒），让下游服务启动时依赖已就绪。
- **Docker 容器**：通过 `docker stop <id>` / `docker start <id>`，保留卷与网络。
- **保留策略**：默认 **1 小时**（可设 1 分钟到 30 天，或永久保留）；可随时「全部清除」。
- **关闭持久化**：关掉 **设置 → 重启历史 → 启用历史** 后不再写快照，该区域也会隐藏。
- **注意**：只记录从 PortWatch 停止的进程；终端里手动杀掉的不会出现。重启直接拉起二进制而非 shell，因此 nvm/pyenv 等只存在于 shell 初始化的工具必须已在捕获的环境里解析好。

### 监控与告警

| 标记 | 含义 |
|---|---|
| **僵尸 Zombie** | 连续 3 次扫描都处于 `CLOSE_WAIT`（真实连接泄漏） |
| **冲突 Conflict** | 多个互不相关的 PID 监听同一端口 |
| **工作进程组 `×N`** | 主进程与 worker 共享同一监听套接字（Python `multiprocessing`、gunicorn、uvicorn、nginx、Node cluster）；折叠为一行并汇总 CPU/内存，不算冲突 |
| **CPU 偏高** | 超过阈值（默认 50%） |
| **内存偏高** | 超过阈值（默认 500 MB） |

### 动态菜单栏图标

| 状态 | 图标 |
|---|---|
| 没有项目端口 | 闭眼 |
| 1–3 个端口 | 睁眼 |
| 4–8 个端口 | 实心眼 |
| 9 个以上端口，或项目里有僵尸 | 警告眼睛 |

有新版本时保留填充级别并加警告徽标（0–3 为空心，4–8 为实心）。

### 通知

可选的 macOS 通知（默认关闭），每类三档：<kbd>关闭</kbd> · <kbd>仅项目</kbd> · <kbd>全部</kbd>

- **新端口**：有新 TCP 端口开始监听
- **端口冲突**：两个进程争用同一端口

### 忽略进程 *(v2.0 新增)*

隐藏只为进程间通信开回环端口的工具内部进程，例如 `claude`、`rapportd`、`controlcenter`、`Discord`、`PyCharm` 等。按进程名 **不区分大小写精确匹配**，在 **设置 → 忽略的进程** 配置。

- **一键忽略**：右键端口行 → **忽略“<进程>”** 立即加入并移除该行；查看被忽略项时提供 **停止忽略**。同一菜单还提供 **复制 URL**、**在访达中显示**、**在终端中打开**（优先 iTerm2，否则 Terminal.app，定位到进程工作目录），以及不截断的完整 **命令** / **工作目录** / **可执行文件路径**。
- **临时查看**：在设置中打开 **在弹窗中显示被忽略项**，或在弹窗聚焦时按 **⌘I**，被忽略的行以变暗样式和「已忽略」标签显示；悬停仍可打开/停止，无需先取消忽略。快捷键仅本进程有效（NSEvent 监听）并避让文本输入，不会抢输入框的 ⌘I。

### 设置

内嵌在弹窗中，无独立窗口；所有设置持久化到 `UserDefaults`。

<p align="center">
  <img src="screenshots/settings.png" width="380" alt="设置——监控、通知、关键词" />
  &nbsp;
  <img src="screenshots/settings_2.png" width="380" alt="设置——数据库、MCP、忽略的进程、关于" />
</p>

- CPU 与内存告警阈值（滑块）
- 刷新间隔（3–30 秒）
- 通知偏好（按类别三档）
- 角色检测关键词（可编辑标签）
- **忽略的进程** 列表（可编辑标签）+ **在弹窗中显示** 开关（⌘I）
- **重启历史**：启用/禁用 + 保留时长 + 清除全部快照
- **端口列表分组**：按来源 / 按角色视图 + 列表排序（自动、名称、端口数量）
- **语言** 与 **开机自动启动** 位于「关于」上方
- **界面语言**：简体中文 / English，默认跟随系统语言（中文系统默认简体中文，其他默认英文）
- 版本信息 + 一键检查更新
- 恢复默认设置 / 卸载

### 开机自动启动

设置 → **启动 → 开机自动启动** 使用原生 `SMAppService.mainApp` 注册主应用。登录后 PortWatch 静默启动：不弹窗口或弹窗、无 Dock 图标、无声音、不抢焦点，只显示菜单栏图标并立即后台扫描。再次启动会交接给已有实例。注册错误或系统需要批准时会在设置里提示；关闭开关、恢复默认设置或卸载都会移除登录项。

### 自动更新

启动时（之后每 2 小时）查询 GitHub Releases API，有新版本时在菜单栏图标和弹窗顶部横幅提示。一键更新会下载新的 `.app`，用辅助脚本替换当前应用并重启。

---

## 安装

### 下载

1. 打开 [**Releases**](https://github.com/Alex375/port-watch/releases/latest)
2. 下载 `PortWatch.zip`
3. 解压并把 `PortWatch.app` 移到 `/Applications`

支持 **macOS 14（Sonoma）及以上**，Intel 与 Apple Silicon 通用二进制。

### 首次启动（未签名应用）

> 应用没有 Apple 开发者证书签名，macOS 会拦截首次启动。

1. 双击 `PortWatch.app`，系统提示无法打开
2. 打开 **系统设置 → 隐私与安全性**
3. 向下滚动，看到「已阻止使用 PortWatch」
4. 点 **仍要打开**

只需操作一次。

---

## 卸载

| 方式 | 做法 |
|---|---|
| **在应用内** | 设置 → 卸载 PortWatch…（有确认） |
| **独立脚本** | `./uninstall.sh` |

两种方式都会移除 `.app`、`UserDefaults`、缓存、日志和残留进程，并注销登录项。

---

## 从源码构建

> 需要 **macOS 26+** 和 **Xcode**（App Store 免费下载）。

```bash
# 调试构建
xcodebuild -scheme PortWatch -configuration Debug build

# 发布构建（.app）
xcodebuild -scheme PortWatch -configuration Release build

# 运行完整测试
xcodebuild -scheme PortWatch test

# 只运行单个测试
xcodebuild -scheme PortWatch -only-testing:PortWatchTests/TestClassName/testMethodName test
```

---

## 技术栈

| 组件 | 技术 |
|---|---|
| 语言 | **Swift 6.0**（严格并发） |
| 界面 | **SwiftUI** 承载于原生 AppKit `NSStatusItem` + `NSPopover` |
| 并发 | `@Observable` · `@MainActor` · `Task.detached` · `TaskGroup` · `Sendable` |
| 端口扫描 | macOS 原生 **`libproc`**（`import Darwin`） |
| Docker 识别 | `docker ps --format json` |
| 持久化 | `UserDefaults` |
| 通知 | `UNUserNotificationCenter` |
| 持续集成 | **GitHub Actions**（`macos-26`） |
| 登录项 | **`SMAppService.mainApp`** |
| 最低系统 | **macOS 14.0**（Sonoma），Intel + Apple Silicon 通用二进制 |

---

## 参与贡献

### Git 工作流

```
feature/xxx ──合并──▸ dev ──PR──▸ main ──自动──▸ GitHub Release
                        │           │
                     运行 CI     CI + @Alex375 审查
```

1. 从 `dev` 拉分支：`git checkout dev && git checkout -b feature/my-feature`
2. 编码、提交、推送
3. 合并到 `dev`（CI 测试必须通过）
4. 发起 `dev` → `main` 的 PR
5. PR 需要 CI + @Alex375 审查
6. 合并到 `main` 后：GitHub Actions 构建 Release `.app` 并自动发布

### 版本号

版本号来自 `Info.plist`（`CFBundleShortVersionString`）。每次向 `main` 提 PR 前递增，否则会跳过发布。

| 改动类型 | 递增 | 示例 |
|---|---|---|
| 修复 / 小调整 | 补丁 | `2.0.0` → `2.0.1` |
| 新功能 | 次版本 | `2.0.0` → `2.1.0` |
| 不兼容改动 | 主版本 | `2.0.0` → `3.0.0` |

---

## 许可证

个人使用。
