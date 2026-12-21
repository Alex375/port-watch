**English** | [简体中文](README.zh-CN.md)

<p align="center">
  <img src="screenshots/app_icon.png" width="128" alt="PortWatch icon" />
</p>

<h1 align="center">PortWatch</h1>

<p align="center">
  <strong>A lightweight macOS menubar app that monitors open TCP ports, identifies projects & processes, and lets you kill them — without leaving your workflow.</strong>
</p>

<p align="center">
  <a href="https://github.com/Alex375/port-watch/releases/latest"><img src="https://img.shields.io/github/v/release/Alex375/port-watch?label=Latest%20Release&color=blue" alt="Latest Release"></a>
  <a href="https://github.com/Alex375/port-watch/releases/latest"><img src="https://img.shields.io/github/downloads/Alex375/port-watch/total?color=success&label=Downloads" alt="Downloads"></a>
  <img src="https://img.shields.io/badge/platform-macOS%2014%2B%20%C2%B7%20Intel%20%2B%20Apple%20Silicon-lightgrey?logo=apple" alt="macOS 14+ · Intel + Apple Silicon">
  <img src="https://img.shields.io/badge/Swift-6.0-orange?logo=swift" alt="Swift 6.0">
  <a href="https://github.com/Alex375/port-watch/actions"><img src="https://img.shields.io/github/actions/workflow/status/Alex375/port-watch/ci.yml?branch=dev&label=CI" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-Personal%20use-blue" alt="License"></a>
</p>

<p align="center">
  <a href="#why-portwatch">Why</a> •
  <a href="#features">Features</a> •
  <a href="#installation">Install</a> •
  <a href="#build-from-source">Build</a> •
  <a href="#contributing">Contribute</a>
</p>

---

## Why PortWatch?

Ever run `lsof -i -P | grep LISTEN` to figure out what's hogging port `3000`? PortWatch does it for you — continuously, visually, and with one-click kill.

> **Zero dependencies.** No `lsof`, no Python, no external tools. Native macOS `libproc` APIs only.

<p align="center">
  <img src="screenshots/menubar.png" alt="PortWatch in the macOS menubar" width="420" />
  <br />
  <em>PortWatch lives in your menubar — always visible, never in the way.</em>
</p>

- **Source-aware** — groups ports by app, project, Docker container, Homebrew, system service, or a custom list; with a compatible role view
- **Role tagging** — spot Front, Back, DB, Cache, MCP or Claude at a glance; override it per service from the right-click menu
- **Manual lists** — share a service across lists, create named lists, collapse and sort sections
- **Silent by default** — no Dock icon, no popups, just the menubar; optional silent launch at login
- **Fast & native** — Swift 6, `@Observable`, `Sendable`; SwiftUI in a native AppKit status item and popover
- **Verified kills** — `SIGTERM` → poll → `SIGKILL` → confirm dead, with full error reports

---

## Features

### Port Detection

Real-time scanning of all open TCP ports via native macOS APIs (`libproc`).

- Displays **port number · process name · PID · command line · uptime**
- Filters out client-side connection remnants (`CLOSE_WAIT` / `TIME_WAIT` without a matching `LISTEN`)
- Deduplicates dual-stack IPv4/IPv6 listeners
- Auto-refresh every **10s** (configurable: 3s – 30s) with manual refresh button

<p align="center">
  <img src="screenshots/main_screen_en.png" width="420" alt="Ports grouped by source: one project with three services, Homebrew and desktop apps" />
  <br />
  <em>Ports grouped by source, with role badges, real app icons, collapsible lists and one-click actions.</em>
</p>

### Smart Project Grouping

In the default **By source** view, ports are grouped by their real origin, in this priority order:

| Priority | Method | Example |
|:---:|---|---|
| **1** | **Docker** — exposed host ports of running containers (`docker ps`) | `Docker: tosse-db` on `:5432` |
| **2** | **Desktop apps** — enclosing `.app`, including helpers the app launches | DeepSeek Harness and its `cloudflared` |
| **3** | **Git root** — nearest `.git` above the process `cwd` | `orders-api` under `_pw_demo` |
| **4** | **Project manifest** — no Git root: nearest `package.json`, `pnpm-workspace.yaml`, `pyproject.toml`, `Cargo.toml`, `go.mod`, `Package.swift` or `.xcodeproj` | projects run by Homebrew Python/Node |
| **5** | **Homebrew** — Homebrew services outside a project | `postgres` under `/opt/homebrew` |
| **6** | **System** — macOS / Unix bundled services | `/usr/libexec/...` |
| **7** | **Other** — anything that cannot be attributed (always last) | unknown CLI binaries |

Runtime bundles such as Homebrew's `Python.app` do not count as desktop apps; attribution stops at shells, and hidden app-profile directories are not project roots.

### Role Tagging

Each process is tagged with a role based on **configurable keyword matching** against folder name, process name and command line.

| Role | Default keywords |
|---|---|
| **Front** | `front` · `web` · `client` · `ui` · `vite` · `webpack` · `next` · `nuxt` |
| **Back** | `back` · `api` · `server` · `uvicorn` · `gunicorn` · `flask` · `django` · `express` · `fastify` |
| **DB** | `postgres` · `mysqld` · `mysql` · `mongod` · `redis-server` · `redis-sentinel` · `mongos` (+ folders `db`, `database`) |
| **Cache** | `memcached` · `rabbitmq-server` |
| **MCP** | `mcp-server` · `mcp_server` · `fastmcp` · `modelcontextprotocol` |
| **Claude** | `claude` · `claude-code` · `@anthropic-ai/claude-code` · `anthropic-ai/claude` |

> All keywords are editable in **Settings → Role detection**. Right-click → **Role** assigns a manual role in either view (in *By source* it changes only the badge; in *By role* it picks the list). **Restore automatic role** removes the override.

### List Views & Manual Attribution

- **By source** *(default)* — real app icons for app groups, collapsible headings (state persists), and a shared badge when one service belongs to several lists.
- **By role** — upstream-style Front / Back / DB / Cache / MCP / Claude lists plus Unclassified. Settings → **Port list grouping** switches views and orders lists: Automatic, Name A → Z / Z → A, or most ports first.
- Right-click → **Show in lists** shares a running service with extra lists or moves it by unticking others; **Restore automatic membership** resets the rule. Rules persist by source, process, executable and port, not PID.
- **New list…** creates a custom list; lists with no running service are hidden, but rules and the list return when a member listens again. Delete a custom list with the trash button beside its heading.
- Counts stay unique: the same listener appears once in the header count and menu-bar badge.

### Process Management

- **Stop individual process** — a single power toggle on every row. `SIGTERM` → 4s polling → `SIGKILL` → 2s polling → verified dead. Docker-backed rows route through `docker stop <id>` so volumes and network stay intact. If the port comes back under a new PID (e.g. a launchd/Homebrew `KeepAlive` service), PortWatch reports that instead of claiming success; use `brew services stop <name>` to permanently stop such services.
- **Stop entire list** — the heading's power toggle stops every process in the group in parallel with per-process verification. System, Homebrew and Role lists have no mass stop; custom or shared groups ask for confirmation.
- **Safety confirmation** required for *Other* (unidentified) processes and shared services
- **Open in browser** — one click to open `http://localhost:PORT`
- **Zero silent errors** — every failure surfaces a `KillReport` with PID, port, process name and system error message

### Restart ("Recently stopped")

Every time you stop a process from PortWatch, its invocation (executable, argv, environment, cwd, and Docker container id when applicable) is captured and saved so you can relaunch it later with a single click.

- **Recently stopped section** — appears below running ports and lists every saved snapshot grouped by project. Shows the command that will be replayed and how long ago it was captured.
- **Per-port restart** — click the green `▶` on a snapshot to relaunch it. PortWatch waits for the port to bind and clears the snapshot from the list once it's listening again.
- **Per-project restart** — click the project header's `▶` to relaunch every snapshot in that project sequentially by role: **DB → Cache → Back → MCP → Front**, so downstream services see their dependencies already bound (500 ms pause between roles).
- **Docker containers** — stop/restart goes through `docker stop <id>` / `docker start <id>`, preserving volumes and network configuration.
- **Retention** — snapshots are kept for **1 hour** by default (configurable in Settings, 1 min – 30 d, or *Keep forever*). A "Clear all" button wipes them on demand.
- **Disable persistence** — flip **Settings → Restart history → Enable history** off if you'd rather no snapshots ever transit via `UserDefaults`. The "Recently stopped" section disappears from the popover and `SnapshotStore.save` becomes a no-op.
- **Caveats** — only processes stopped *from PortWatch* are snapshotted; a process killed from your terminal won't appear in Recently stopped. Relaunching spawns the binary directly (no shell wrapper), so tooling that only lives in shell init (nvm/pyenv shims) must already be resolved in the captured environment.

### Monitoring & Alerts

| Indicator | Meaning |
|---|---|
| **Zombie** | `CLOSE_WAIT` sustained across 3 consecutive scans (real socket leak) |
| **Conflict** | Multiple *unrelated* PIDs listening on the same port |
| **Worker fleet** `×N` | Master + workers sharing one listening socket (Python `multiprocessing`, gunicorn, uvicorn, nginx, Node cluster). Collapsed into a single row with aggregated CPU/RAM — not a conflict. |
| **High CPU** | Exceeds threshold (default: 50%) |
| **High RAM** | Exceeds threshold (default: 500 MB) |

### Dynamic Menubar Icon

The menubar icon reflects the state of your system at a glance:

| State | Icon |
|---|---|
| No project ports | Eye closed |
| 1–3 ports | Eye open |
| 4–8 ports | Eye filled |
| 9+ ports **or** zombie detected in a project | Eye with warning |

When a new version is available, the eye gets a warning badge while keeping its fill level (outlined for 0–3 ports, filled for 4–8).

### Notifications

Optional macOS notifications (off by default), each with three levels:

<kbd>Off</kbd> · <kbd>Projects only</kbd> · <kbd>All</kbd>

- **New ports** — fires when a new TCP port starts listening
- **Port conflicts** — fires when two processes fight for the same port

### Ignored Processes *(new in v2.0)*

Hide process names that open **loopback servers for IPC** but aren't user-facing services — IDE/tool internals like `claude`, `rapportd`, `controlcenter`, `Discord`, `PyCharm`, etc.

Matching is **case-insensitive exact match** on the process name. Configured in **Settings → Ignored processes**.

- **Ignore in one click** — **right-click any port row** and choose *Ignore “<process>”* to add its process name to the list (no need to open Settings and type it). The row drops out on the spot. Rows you're peeking at (see below) offer the inverse *Stop ignoring* action. The same right-click menu also offers **Copy URL**, **Reveal in Finder**, **Open in Terminal** (iTerm2 if installed, otherwise Terminal.app, rooted at the process's working directory), and **untruncated** *Command* / *Working directory* / *Executable* detail sections — the in-row layout truncates these for density, but the menu spells them out in full.
- **Peek temporarily** — toggle **Show ignored in popover** in the same Settings section, or hit **⌘I** while the popover has focus, to fold ignored rows back into the project list with a dimmed style and an *ignored* pill. Hovering an ignored row still reveals the open/stop actions, so you can kill it without un-ignoring it first. The shortcut is process-local (NSEvent monitor) and yields to text editing surfaces, so it never steals ⌘I from a focused TextField.

### Settings

Inline, no separate window. Everything persists to `UserDefaults`.

<p align="center">
  <img src="screenshots/settings.png" width="380" alt="Settings — Monitoring, notifications, keywords" />
  &nbsp;
  <img src="screenshots/settings_2.png" width="380" alt="Settings — DB, MCP, ignored processes, about" />
</p>

- CPU & RAM alert thresholds (sliders)
- Refresh interval (3–30 seconds)
- Notification preferences (per category, 3 levels)
- Role detection keywords (editable tag chips)
- **Ignored processes** list (editable tag chips) + **Show in popover** toggle (⌘I shortcut)
- **Restart history** — enable/disable + retention (1 min – 30 d, or *Keep forever*) + Clear all snapshots
- **Interface language** — 简体中文 / English; defaults to the system language (Chinese systems start in 简体中文, everything else in English)
- **Port list grouping** — By source / By role view + list order (Automatic, name, most ports first)
- **Launch at login** — silent background start; reset to defaults and uninstall unregister it
- Version info + **one-click update checker**
- Reset to defaults / Uninstall

### Launch at Login

Settings → **Startup → Launch at login** registers the main app with `SMAppService.mainApp`. After logging in, PortWatch starts silently: no window or popover, no Dock icon, no sound or focus stealing — just the menu-bar icon and background scanning. A second launch hands off to the running instance. Registration errors and macOS approval requirements are shown in Settings; turning it off, resetting defaults or uninstalling removes the login item.

### Auto-Update

Checks the GitHub Releases API at launch (then every 2 hours) and flags a new version both in the menubar icon and with a banner at the top of the popover. One-click update: downloads the new `.app`, replaces the current one via a helper script, and relaunches.

---

## Installation

### Download

1. Go to [**Releases**](https://github.com/Alex375/port-watch/releases/latest)
2. Download `PortWatch.zip`
3. Unzip and move `PortWatch.app` to `/Applications`

Runs on **macOS 14 (Sonoma) or later**, on both **Intel and Apple Silicon** Macs (universal binary).

### First Launch (unsigned app)

> The app is **not signed** with an Apple Developer certificate. macOS will block the first launch.

1. Double-click `PortWatch.app` — macOS shows *"cannot be opened"*
2. Open **System Settings → Privacy & Security**
3. Scroll down — you'll see *"PortWatch was blocked"*
4. Click **Open Anyway**

This is only needed once.

---

## Uninstall

| Method | How |
|---|---|
| **From the app** | Settings → *Uninstall PortWatch…* (with confirmation) |
| **Standalone script** | `./uninstall.sh` |

Both remove the `.app`, `UserDefaults` preferences, caches, logs, and any residual process.

---

## Build from Source

> Requires **Xcode** (free from the App Store) on **macOS 26+**.

```bash
# Debug build
xcodebuild -scheme PortWatch -configuration Debug build

# Release build (.app)
xcodebuild -scheme PortWatch -configuration Release build

# Run the full test suite
xcodebuild -scheme PortWatch test

# Run a single test
xcodebuild -scheme PortWatch -only-testing:PortWatchTests/TestClassName/testMethodName test
```

---

## Tech Stack

| Component | Technology |
|---|---|
| Language | **Swift 6.0** (strict concurrency) |
| UI | **SwiftUI** in a native AppKit `NSStatusItem` + `NSPopover` |
| Concurrency | `@Observable` · `@MainActor` · `Task.detached` · `TaskGroup` · `Sendable` |
| Port scanning | Native macOS **`libproc`** APIs (`import Darwin`) |
| Docker detection | `docker ps --format json` |
| Persistence | `UserDefaults` |
| Notifications | `UNUserNotificationCenter` |
| CI/CD | **GitHub Actions** (`macos-26` runner) |
| Login item | **`SMAppService.mainApp`** |
| Min. macOS | **14.0** (Sonoma) — universal binary (Intel + Apple Silicon) |

---

## Contributing

### Git Workflow

```
feature/xxx ──merge──▸ dev ──PR──▸ main ──auto──▸ GitHub Release
                        │           │
                     CI tests    CI tests + review @Alex375
```

1. Branch from `dev`: `git checkout dev && git checkout -b feature/my-feature`
2. Code, commit, push
3. Merge into `dev` (CI tests must pass)
4. Open a PR `dev` → `main`
5. PR requires CI + review from @Alex375
6. On merge to `main`: GitHub Actions builds a Release `.app` and publishes a GitHub Release

### Versioning

Version is read from `Info.plist` (`CFBundleShortVersionString`). Bump it before each PR to `main` — otherwise the release is skipped.

| Change type | Version bump | Example |
|---|---|---|
| Bug fix / tweak | Patch | `2.0.0` → `2.0.1` |
| New feature | Minor | `2.0.0` → `2.1.0` |
| Breaking change | Major | `2.0.0` → `3.0.0` |

---

## License

Personal use.
