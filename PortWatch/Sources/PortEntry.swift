import Foundation

/// TCP connection state, mapped from TSI_S_* constants in sys/proc_info.h
enum TCPState: Int32, Sendable {
    case closed      = 0
    case listen      = 1
    case synSent     = 2
    case synReceived = 3
    case established = 4
    case closeWait   = 5
    case finWait1    = 6
    case closing     = 7
    case lastAck     = 8
    case finWait2    = 9
    case timeWait    = 10

    var displayName: String {
        switch self {
        case .closed:      "CLOSED"
        case .listen:      "LISTEN"
        case .synSent:     "SYN_SENT"
        case .synReceived: "SYN_RECV"
        case .established: "ESTABLISHED"
        case .closeWait:   "CLOSE_WAIT"
        case .finWait1:    "FIN_WAIT_1"
        case .closing:     "CLOSING"
        case .lastAck:     "LAST_ACK"
        case .finWait2:    "FIN_WAIT_2"
        case .timeWait:    "TIME_WAIT"
        }
    }

    /// True if the state is a candidate for zombie flagging.
    /// `TIME_WAIT` is a normal TCP state (2*MSL cleanup after clean close) and is never a zombie.
    /// `CLOSE_WAIT` only indicates a real zombie when it persists across several scans (see `PortEntryDisplay.isZombie`).
    var isZombieCandidate: Bool {
        self == .closeWait
    }
}

/// One open TCP port with its owning process info.
struct PortEntry: Identifiable, Sendable {
    let id: String
    let port: UInt16
    let pid: Int32
    /// Parent PID (from `proc_bsdinfo.pbi_ppid`). 0 if unavailable.
    /// Used to detect worker fleets (e.g. Python multiprocessing, gunicorn, uvicorn) —
    /// child processes that inherit the listening socket from a master via fork.
    let ppid: Int32
    let processName: String
    let processPath: String
    let commandLine: String
    /// Full argv captured from KERN_PROCARGS2, preserved for relaunch.
    let arguments: [String]
    /// Environment captured from KERN_PROCARGS2, preserved for relaunch.
    let environment: [String: String]
    let cwd: String
    let tcpState: TCPState
    let processStartTime: Date
    let residentMemoryBytes: UInt64
    let totalCPUTimeNs: UInt64
    let projectName: String
    let worktreeName: String?
    /// Stable project identity used as the key in `SnapshotStore`. See `ProjectDetector.ProjectInfo.key`.
    let projectKey: String
    /// Non-nil when this port is backed by a running docker container — relaunch goes
    /// through `docker start/stop` instead of SIGTERM on the daemon process.
    let dockerContainerID: String?

    var uptime: TimeInterval {
        Date().timeIntervalSince(processStartTime)
    }

    var uptimeFormatted: String { uptimeFormatted(in: nil) }

    func uptimeFormatted(in language: ResolvedLanguage?, bundle: Bundle = .main) -> String {
        let seconds = Int(uptime)
        if seconds < 60 {
            return L10n.text("relative.uptime.seconds", ["value": "\(seconds)"], language: language, bundle: bundle)
        }
        let minutes = seconds / 60
        if minutes < 60 {
            return L10n.text("relative.uptime.minutes", ["value": "\(minutes)"], language: language, bundle: bundle)
        }
        let hours = minutes / 60
        let remainingMin = minutes % 60
        return L10n.text("relative.uptime.hoursMinutes", [
            "hours": "\(hours)",
            "minutes": String(format: "%02d", remainingMin),
        ], language: language, bundle: bundle)
    }

    var memoryMB: Double {
        Double(residentMemoryBytes) / (1024 * 1024)
    }

    /// `http://localhost:<port>` — the URL the row's globe action opens and the
    /// context menu's "Copy URL" copies. Centralised so both stay in sync.
    var localhostURLString: String {
        "http://localhost:\(port)"
    }

    /// Cwd with ~ substitution.
    var shortCwd: String {
        guard !cwd.isEmpty else { return "" }
        var path = cwd
        if let home = ProcessInfo.processInfo.environment["HOME"], path.hasPrefix(home) {
            path = "~" + path.dropFirst(home.count)
        }
        return path
    }

    /// Last folder name from cwd (e.g. "backend", "frontend").
    var cwdFolder: String {
        guard !cwd.isEmpty else { return "" }
        return URL(fileURLWithPath: cwd).lastPathComponent
    }

    /// Role label computed at scan time from configurable keywords.
    let roleLabel: String?

    /// SF Symbol for the role.
    let roleIcon: String?

    /// Path of the enclosing user `.app` bundle that this process belongs to —
    /// either its own executable or an ancestor that spawned it (e.g. DSH's
    /// bundled cloudflared child). Nil when no user app owns it.
    var owningAppBundlePath: String? = nil

    /// SF Symbol for a role label, used when a role is assigned manually.
    static func roleIcon(for label: String) -> String? {
        switch label {
        case "Front": return "globe"
        case "Back": return "server.rack"
        case "DB": return "externaldrive.fill"
        case "Cache": return "bolt.horizontal"
        case "MCP": return "cpu"
        case "Claude": return "ClaudeLogo"
        default: return nil
        }
    }

    /// Build a `LaunchSnapshot` from this entry — used at kill-time to remember how to
    /// relaunch the process later. Environment variables are scrubbed here: the snapshot
    /// set is persisted to UserDefaults plaintext and must never carry raw secrets.
    func toSnapshot(containerID: String? = nil) -> LaunchSnapshot {
        LaunchSnapshot(
            projectKey: projectKey,
            projectName: projectName,
            port: port,
            processName: processName,
            roleLabel: roleLabel,
            roleIcon: roleIcon,
            cwd: cwd,
            executablePath: processPath,
            arguments: arguments,
            environment: EnvScrubber.scrub(environment),
            capturedAt: Date(),
            dockerContainerID: containerID ?? dockerContainerID
        )
    }

    /// Compute role from keywords. Called at scan time with settings values.
    static func detectRole(
        folder: String, process: String, cmd: String,
        frontKeywords: [String], backKeywords: [String],
        dbKeywords: [String], dbProcessNames: [String],
        mcpKeywords: [String] = [],
        claudeKeywords: [String] = []
    ) -> (label: String?, icon: String?) {
        let f = folder.lowercased()
        let p = process.lowercased()
        let c = cmd.lowercased()

        // DB
        if dbProcessNames.contains(p) || dbKeywords.contains(where: { f.contains($0) }) {
            return ("DB", "externaldrive.fill")
        }
        // Claude (detect before MCP so the Claude CLI itself is tagged "Claude"
        // even when it also spawns MCP child processes).
        if claudeKeywords.contains(where: { p.contains($0) || c.contains($0) }) {
            return ("Claude", "ClaudeLogo")
        }
        // MCP
        if mcpKeywords.contains(where: { p.contains($0) || c.contains($0) || f.contains($0) }) {
            return ("MCP", "cpu")
        }
        // Front
        if frontKeywords.contains(where: { f.contains($0) || c.contains($0) }) {
            return ("Front", "globe")
        }
        // Back
        if backKeywords.contains(where: { f.contains($0) || c.contains($0) }) {
            return ("Back", "server.rack")
        }
        // Cache
        if ["memcached", "rabbitmq-server"].contains(p) {
            return ("Cache", "bolt.horizontal")
        }
        return (nil, nil)
    }
}

/// CPU usage computed from two scan samples.
struct CPUSample: Sendable {
    let pid: Int32
    let totalCPUTimeNs: UInt64
    let wallTime: Date
}

/// A PortEntry enriched with cross-scan computed data.
struct PortEntryDisplay: Identifiable, Sendable {
    let entry: PortEntry
    /// CPU usage — aggregated across master + workers when this is a fleet.
    let cpuPercent: Double?

    /// True when the socket has been stuck in `CLOSE_WAIT` long enough to be considered a real leak
    /// (the app forgot to call `close()`). Transient CLOSE_WAIT is normal during connection teardown.
    let isZombie: Bool

    /// Number of worker processes collapsed into this display row. 0 for isolated processes.
    let workerCount: Int

    /// PIDs of the collapsed workers (not including the master). Used to kill the whole fleet.
    let workerPIDs: [Int32]

    /// Resident memory aggregated across master + workers. `nil` when this is not a fleet —
    /// fall back to `entry.residentMemoryBytes`.
    let aggregatedMemoryBytes: UInt64?

    /// True when this row was surfaced via the "Show ignored" toggle (issue #26) —
    /// it normally would be hidden because its process name is in the user's ignore list.
    /// Stamped at scan time so the UI can branch on it in O(1) without re-scanning the
    /// ignored bucket per row.
    let isIgnored: Bool

    /// Role assigned by the user to this service; takes precedence over the
    /// keyword-detected `entry.roleLabel` without rewriting scan data.
    var manualRoleLabel: String? = nil

    var effectiveRoleLabel: String? { manualRoleLabel ?? entry.roleLabel }
    var effectiveRoleIcon: String? {
        manualRoleLabel.map(PortEntry.roleIcon(for:)) ?? entry.roleIcon
    }

    init(
        entry: PortEntry,
        cpuPercent: Double?,
        isZombie: Bool,
        workerCount: Int = 0,
        workerPIDs: [Int32] = [],
        aggregatedMemoryBytes: UInt64? = nil,
        isIgnored: Bool = false,
        manualRoleLabel: String? = nil
    ) {
        self.entry = entry
        self.cpuPercent = cpuPercent
        self.isZombie = isZombie
        self.workerCount = workerCount
        self.workerPIDs = workerPIDs
        self.aggregatedMemoryBytes = aggregatedMemoryBytes
        self.isIgnored = isIgnored
        self.manualRoleLabel = manualRoleLabel
    }

    var id: String { entry.id }

    /// Memory in MB — aggregated for fleets, single-process otherwise.
    var memoryMB: Double {
        Double(aggregatedMemoryBytes ?? entry.residentMemoryBytes) / (1024 * 1024)
    }

    /// Human-readable command summary. Shows the command line if available, otherwise process name.
    var commandSummary: String {
        if !entry.commandLine.isEmpty {
            return entry.commandLine
        }
        return entry.processName
    }
}

/// A list of port entries sharing one display group (a project, an app, a source, or a role).
struct ProjectGroup: Sendable {
    let projectName: String
    let entries: [PortEntryDisplay]
    var kind: PortGroupKind = .project
    /// Enclosing `.app` bundle for app groups; lets the UI show the real app icon.
    var bundlePath: String? = nil
    /// Stable UUID of the user-created list when `kind == .custom`.
    var customListID: String? = nil
    /// Stable identifier of the bucket (source ID, role key, custom-list UUID);
    /// display titles can change or collide without affecting identity.
    var groupID: String? = nil
    /// Distinguishes a role or source group from a project with the same title.
    var id: String { groupID ?? "\(kind.rawValue):\(projectName)" }
}

/// Result of a kill operation shown to the user.
struct KillReport: Sendable {
    let content: LocalizedText
    let isError: Bool

    init(content: LocalizedText, isError: Bool) {
        self.content = content
        self.isError = isError
    }

    init(message: String, isError: Bool) {
        self.init(content: .literal(message), isError: isError)
    }

    var message: String { L10n.resolve(content) }

    func message(in language: ResolvedLanguage, bundle: Bundle = .main) -> String {
        L10n.resolve(content, language: language, bundle: bundle)
    }
}
