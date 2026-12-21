import AppKit
import SwiftUI

/// Single port row — redesigned card layout.
///
/// Layout philosophy:
///   ┃ 3000      [Back]      15min
///   ┃ node · PID 2345
///   ┃ node server.js  ~/repo
///   ↑
///   accent bar (role color, full height)
///
/// - Port number is the visual hero (large, monospace).
/// - Role is conveyed by a colored accent strip on the left, plus a compact badge.
/// - Actions (kill, open in browser) fade in on hover to reduce permanent noise.
/// - Warning state tints the whole card background.
struct PortRowView: View {
    let display: PortEntryDisplay
    let isKilling: Bool
    let isConflict: Bool
    let isPendingConfirmation: Bool
    /// True when this row is only being shown because the user toggled
    /// "Show ignored". Renders dimmed with an "ignored" pill (issue #26); the
    /// hover open/stop actions stay available so it can still be killed.
    var isIgnored: Bool = false
    /// True when manual rules place this listener in more than one list.
    var isShared: Bool = false
    /// Destinations available in the right-click membership menu.
    var membershipOptions: [PortMembershipOption] = []
    var hasManualMembership: Bool = false
    let settings: AppSettings
    let onKill: () -> Void
    let onOpen: () -> Void
    let onConfirmKill: () -> Void
    let onCancelKill: () -> Void
    /// Right-click → "Ignore" — adds this process name to the ignored list.
    var onIgnore: () -> Void = {}
    /// Right-click → "Stop ignoring" — only meaningful for rows already shown via
    /// the "Show ignored" toggle (`isIgnored == true`).
    var onUnignore: () -> Void = {}
    /// Right-click → list membership. Toggling one destination keeps the other memberships.
    var onToggleMembership: (String) -> Void = { _ in }
    /// Right-click → restore automatic attribution for this service.
    var onResetMembership: () -> Void = {}
    /// Right-click → create a new custom source list for this service.
    var onCreateCustomList: () -> Void = {}
    /// Role view: assign or clear an explicit role for this service.
    var onSetRole: (String) -> Void = { _ in }
    var onResetRole: () -> Void = {}

    @State private var isHovered = false
    @State private var isExpanded = false

    /// For fleets, scale the CPU threshold by the number of processes so the warning
    /// reflects abnormal per-process load rather than the raw sum (N workers × 100% each
    /// would otherwise always trip a 50% threshold). Honest total is still shown in the pill.
    private var cpuThresholdForRow: Double {
        isFleet ? settings.cpuThreshold * Double(display.workerCount + 1) : settings.cpuThreshold
    }
    private var cpuOver: Bool { (display.cpuPercent ?? 0) > cpuThresholdForRow }
    private var ramOver: Bool { display.memoryMB > settings.ramThresholdMB }
    private var isFleet: Bool { display.workerCount > 0 }
    /// Persistent zombie flag from `PortMonitor` — only true after N consecutive CLOSE_WAIT scans (PR #11).
    private var isZombie: Bool { display.isZombie }
    private var hasWarning: Bool { isZombie || cpuOver || ramOver || isConflict }

    /// Primary color that drives the accent strip and role-related tints.
    private var accentColor: Color {
        if isPendingConfirmation { return .orange }
        if isZombie { return .red }
        if cpuOver || ramOver { return .orange }
        if let label = display.effectiveRoleLabel { return roleColor(label) }
        return .secondary
    }

    /// Subtle background tint — stronger when the row is in a warning state.
    private var backgroundTint: Color {
        if isPendingConfirmation { return .orange.opacity(0.12) }
        if isZombie { return .red.opacity(0.07) }
        if cpuOver || ramOver { return .orange.opacity(0.05) }
        if isHovered { return .primary.opacity(0.06) }
        return .primary.opacity(0.035)
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left accent strip — role color, full height
            Rectangle()
                .fill(accentColor.opacity(0.7))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 5) {
                topRow
                subtitleRow
                if isExpanded && !display.commandSummary.isEmpty {
                    commandLine
                        .transition(.opacity)
                }
                if hasWarning {
                    warningRow
                }
                if isPendingConfirmation {
                    confirmationRow
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .padding(.vertical, 10)
            .padding(.leading, 12)
            .padding(.trailing, 10)
        }
        .background(backgroundTint, in: RoundedRectangle(cornerRadius: 8))
        // Undim on hover so the revealed stop/open buttons don't look disabled.
        .opacity(isIgnored && !isHovered ? 0.55 : 1.0)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .onTapGesture {
            guard !display.commandSummary.isEmpty else { return }
            withAnimation(.easeInOut(duration: 0.18)) {
                isExpanded.toggle()
            }
        }
        .contextMenu { rowContextMenu }
    }

    // MARK: - Right-click context menu

    /// Character budget per wrapped detail line. A macOS context menu is NSMenu-backed and
    /// each item renders on a single, truncating line, so we pre-wrap long values into short
    /// lines that comfortably fit the menu's width in the system font (proportional, so this
    /// is deliberately conservative). See `wrappedLines(_:width:)`.
    private static let detailWrapWidth = 56
    /// Hard ceiling on wrapped lines per detail section so a pathological multi-kilobyte
    /// command line can't produce an absurdly tall menu; the remainder is summarised.
    private static let maxDetailLines = 60

    /// Right-click menu. Actions first (open/copy/reveal/terminal), then the ignore/unignore
    /// toggle, and finally the *untruncated* detail sections (full command, working directory,
    /// executable) at the bottom. The detail sections deliberately spell things out in full:
    /// the in-row layout truncates the command and cwd for density, but a context menu can
    /// afford to be verbose, so this is where the user reads the complete values.
    @ViewBuilder
    private var rowContextMenu: some View {
        Divider()

        if settings.listDisplayMode == .byApp {
            if !membershipOptions.isEmpty || display.manualRoleLabel != nil {
                Section(L10n.text("row.membership")) {
                    ForEach(membershipOptions) { option in
                        Button {
                            onToggleMembership(option.id)
                        } label: {
                            Label(option.title, systemImage: option.isMember ? "checkmark.circle.fill" : "circle")
                        }
                    }
                    Button(action: onCreateCustomList) {
                        Label(L10n.text("row.membershipNew"), systemImage: "plus.circle")
                    }
                }
                if hasManualMembership {
                    Button(action: onResetMembership) {
                        Label(L10n.text("row.membershipReset"), systemImage: "arrow.uturn.backward")
                    }
                }
                Divider()
            }
        }

        // Roles are available in both views: in the role view they change grouping;
        // in the by-app view they stay an auxiliary label on each row.
        Section(L10n.text("row.role")) {
            ForEach(PortGrouping.assignableRoles, id: \.self) { role in
                Button { onSetRole(role) } label: {
                    Label(L10n.roleName(role), systemImage: display.effectiveRoleLabel == role ? "checkmark.circle.fill" : "circle")
                }
            }
        }
        if display.manualRoleLabel != nil {
            Button(action: onResetRole) {
                Label(L10n.text("row.roleReset"), systemImage: "arrow.uturn.backward")
            }
        }
        Text(L10n.text("row.roleHint"))
        Divider()

        Button(action: onOpen) {
            Label(L10n.text("row.openURL", ["url": display.entry.localhostURLString]), systemImage: "globe")
        }
        Button(action: copyURL) {
            Label(L10n.text("row.copyURL"), systemImage: "doc.on.doc")
        }

        // Filesystem actions only make sense when we captured a working directory.
        if !display.entry.cwd.isEmpty {
            Divider()
            Button(action: revealInFinder) {
                Label(L10n.text("row.revealInFinder"), systemImage: "folder")
            }
            Button(action: openInTerminal) {
                Label(L10n.text("row.openInTerminal"), systemImage: "terminal")
            }
        }

        Divider()

        if isIgnored {
            Button(action: onUnignore) {
                Label(L10n.text("row.stopIgnoring", ["process": display.entry.processName]), systemImage: "eye")
            }
        } else {
            Button(action: onIgnore) {
                Label(L10n.text("row.ignore", ["process": display.entry.processName]), systemImage: "eye.slash")
            }
        }

        Divider()

        detailSection(L10n.text("row.detail.command"), fullCommand)
        if !display.entry.cwd.isEmpty {
            detailSection(L10n.text("row.detail.cwd"), display.entry.cwd)
        }
        if !display.entry.processPath.isEmpty {
            detailSection(L10n.text("row.detail.executable"), display.entry.processPath)
        }
    }

    /// The complete invocation: the raw argv joined with spaces (so the full executable path
    /// and every flag are present), falling back to the single-line summary when argv wasn't
    /// captured. Wrapped by `detailSection` so it never truncates in the menu.
    private var fullCommand: String {
        let argv = display.entry.arguments
        return argv.isEmpty ? display.commandSummary : argv.joined(separator: " ")
    }

    /// A "detail" section whose value is shown in full as a stack of non-interactive,
    /// pre-wrapped label rows — the menu can't wrap a single item, so we wrap ourselves.
    @ViewBuilder
    private func detailSection(_ title: String, _ value: String) -> some View {
        Section(title) {
            let capped = Self.cappedDetailLines(
                Self.wrappedLines(value, width: Self.detailWrapWidth),
                max: Self.maxDetailLines
            )
            ForEach(Array(capped.shown.enumerated()), id: \.offset) { _, line in
                Text(line)
            }
            if capped.overflow > 0 {
                Text(L10n.text("row.moreLines", ["count": "\(capped.overflow)"]))
            }
        }
    }

    /// Cap a list of wrapped detail lines at `max`, returning the visible prefix plus the
    /// number of overflow lines dropped. Pure + `nonisolated` so the `maxDetailLines`
    /// guard-rail arithmetic is unit-testable without constructing a live view.
    nonisolated static func cappedDetailLines(_ lines: [String], max: Int) -> (shown: [String], overflow: Int) {
        guard lines.count > max else { return (lines, 0) }
        return (Array(lines.prefix(max)), lines.count - max)
    }

    /// Greedily wrap `text` into lines no longer than `width` characters for display inside an
    /// NSMenu-backed context menu (each item renders on a single, truncating line — so we
    /// pre-wrap rather than rely on the OS). Breaks after the last "/" or space within the
    /// window so paths/commands stay readable, hard-splitting any run longer than `width`.
    /// The concatenation of the returned lines always equals `text` (no characters lost or
    /// added). `nonisolated` + pure so the unit suite can exercise it directly.
    nonisolated static func wrappedLines(_ text: String, width: Int) -> [String] {
        guard width > 0, text.count > width else { return [text] }
        let chars = Array(text)
        let n = chars.count
        var lines: [String] = []
        var start = 0
        while start < n {
            if n - start <= width {
                lines.append(String(chars[start..<n]))
                break
            }
            let windowEnd = start + width
            var brk = windowEnd // hard break at the width budget by default
            var i = windowEnd - 1
            while i > start {
                if chars[i] == "/" || chars[i] == " " {
                    brk = i + 1 // break right after the separator to keep it readable
                    break
                }
                i -= 1
            }
            lines.append(String(chars[start..<brk]))
            start = brk
        }
        return lines
    }

    // MARK: - Context menu actions

    /// Copy `http://localhost:<port>` to the system pasteboard.
    private func copyURL() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(display.entry.localhostURLString, forType: .string)
    }

    /// Reveal the process's working directory in Finder (selected in its parent).
    private func revealInFinder() {
        let path = display.entry.cwd
        guard !path.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// Bundle identifiers of terminals that open a folder in a new window rooted there,
    /// in preference order — iTerm2 first (the common developer choice), Apple Terminal as
    /// the always-present fallback. Both reliably accept a directory URL as the open item.
    private static let preferredTerminals = ["com.googlecode.iterm2", "com.apple.Terminal"]

    /// Open a new terminal window rooted at the process's working directory, preferring
    /// iTerm2 then Apple Terminal. If neither resolves (extremely rare — Terminal.app is a
    /// core macOS component), reveal the directory in Finder instead so the action is never
    /// a silent no-op (CLAUDE.md: "zero silent errors").
    private func openInTerminal() {
        let path = display.entry.cwd
        guard !path.isEmpty else { return }
        let dir = URL(fileURLWithPath: path, isDirectory: true)
        let workspace = NSWorkspace.shared
        guard let terminal = Self.preferredTerminals.lazy
            .compactMap({ workspace.urlForApplication(withBundleIdentifier: $0) })
            .first
        else {
            workspace.activateFileViewerSelecting([dir])
            return
        }
        workspace.open([dir], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - Top row: hero port + role + uptime + actions

    private var topRow: some View {
        HStack(alignment: .center, spacing: 10) {
            // Hero port number — monospaced, prominent
            Text(String(display.entry.port))
                .font(.system(size: 18, weight: .semibold, design: .monospaced))
                .foregroundStyle(.primary)

            // Role badge (compact, centered with port)
            if let label = display.effectiveRoleLabel, let icon = display.effectiveRoleIcon {
                roleBadge(icon: icon, label: label)
            }

            // Ignored pill — only visible when the row is being shown via the
            // "Show ignored" toggle. Signals the user this would normally be hidden.
            if isIgnored {
                ignoredBadge
            }

            if isShared {
                sharedBadge
            }

            // Fleet pill — discrete, neutral. Means the row aggregates a master + N workers.
            if isFleet {
                fleetPill
            }

            // Worktree tag — discrete, neutral color
            if let wtName = display.entry.worktreeName {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 8))
                        .foregroundStyle(.orange.opacity(0.7))
                    Text(wtName)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.secondary.opacity(0.10), in: Capsule())
                .help(L10n.text("row.worktreeHelp", ["name": wtName]))
            }

            Spacer(minLength: 6)

            // Expand/collapse indicator — the whole card is tappable to toggle.
            if !display.commandSummary.isEmpty {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .frame(width: 14, height: 14)
            }

            // Actions (hover) or uptime (idle). Ignored rows get the same
            // cluster — "ignored" hides a process from the list, it doesn't
            // protect it from being stopped.
            if isHovered {
                actionsCluster
                    .transition(.opacity)
            } else {
                uptimePill
                    .transition(.opacity)
            }
        }
    }

    private var uptimePill: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock")
                .font(.system(size: 9))
            Text(display.entry.uptimeFormatted)
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
        }
        .foregroundStyle(.tertiary)
    }

    private var actionsCluster: some View {
        HStack(spacing: 8) {
            Button(action: onOpen) {
                Image(systemName: "globe")
                    .font(.system(size: 13))
                    .foregroundStyle(.blue)
            }
            .buttonStyle(.borderless)
            .help(L10n.text("row.openURL", ["url": display.entry.localhostURLString]))

            if isKilling {
                ProgressView()
                    .controlSize(.mini)
                    .frame(width: 14, height: 14)
            } else {
                Button(action: onKill) {
                    Image(systemName: "power.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.red)
                }
                .buttonStyle(.borderless)
                .help(L10n.text("row.stopHelp", ["process": display.entry.processName, "pid": "\(display.entry.pid)"]))
            }
        }
    }

    // MARK: - Subtitle row: process · PID · command · cwd

    private var subtitleRow: some View {
        HStack(spacing: 6) {
            // Process name + PID inline
            HStack(spacing: 6) {
                Text(display.entry.processName)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.85))
                Text("·")
                    .foregroundStyle(.tertiary)
                Text(L10n.text("row.pid", ["pid": "\(display.entry.pid)"]))
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.tertiary)
            }

            Spacer(minLength: 6)

            // cwd on the right
            if !display.entry.cwd.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "folder")
                        .font(.system(size: 9))
                    Text(display.entry.shortCwd)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                .foregroundStyle(.tertiary)
                .help(display.entry.cwd)
            }
        }
    }

    // MARK: - Inline kill confirmation

    private var confirmationRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.orange)
                Text(L10n.text(isShared ? "row.sharedWarning" : "row.unidentifiedWarning"))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Spacer()
                Button(L10n.text("common.cancel"), action: onCancelKill)
                    .buttonStyle(.borderless)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Button(action: onConfirmKill) {
                    Text(L10n.text("row.killProcess"))
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Command line (tertiary info)

    private var commandLine: some View {
        HStack(spacing: 5) {
            Image(systemName: "terminal")
                .font(.system(size: 9))
            Text(display.commandSummary)
                .font(.system(size: 11, design: .monospaced))
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .foregroundStyle(.tertiary)
        .help(display.commandSummary)
    }

    // MARK: - Warning row

    private var warningRow: some View {
        HStack(spacing: 6) {
            if isConflict {
                warningPill(icon: "arrow.triangle.branch", text: L10n.text("row.conflict"), color: .secondary)
            }
            if isZombie {
                warningPill(icon: "xmark.seal.fill", text: L10n.text("row.zombie"), color: .red)
            }
            if let cpu = display.cpuPercent, cpu > cpuThresholdForRow {
                let percent = String(format: "%.0f", cpu)
                warningPill(icon: "cpu", text: L10n.text("row.cpuValue", ["percent": percent]), color: .orange)
                    .help(isFleet
                          ? L10n.text(
                                display.workerCount == 1 ? "row.cpuFleetHelp.one" : "row.cpuFleetHelp.other",
                                ["workers": "\(display.workerCount)"]
                            )
                          : L10n.text("row.cpuUsageHelp"))
            }
            if ramOver {
                let memory = String(format: "%.0f", display.memoryMB)
                warningPill(icon: "memorychip", text: L10n.text("row.memoryValue", ["value": memory]), color: .orange)
                    .help(isFleet
                          ? L10n.text(
                                display.workerCount == 1 ? "row.ramFleetHelp.one" : "row.ramFleetHelp.other",
                                ["workers": "\(display.workerCount)"]
                            )
                          : L10n.text("row.ramHelp"))
            }
            Spacer()
        }
    }

    // MARK: - Fleet pill

    private var fleetPill: some View {
        HStack(spacing: 3) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 8))
            Text("×\(display.workerCount + 1)")
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.secondary.opacity(0.12), in: Capsule())
        .help(L10n.text(
            display.workerCount == 1 ? "row.fleetHelp.one" : "row.fleetHelp.other",
            ["workers": "\(display.workerCount)"]
        ))
    }

    // MARK: - Ignored pill

    private var ignoredBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "eye.slash")
                .font(.system(size: 8))
            Text(L10n.text("row.ignored"))
                .font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.secondary.opacity(0.12), in: Capsule())
        .help(L10n.text("row.ignoredHelp"))
    }

    // MARK: - Shared service pill

    private var sharedBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 8))
            Text(L10n.text("row.shared"))
                .font(.system(size: 9, weight: .medium))
        }
        .foregroundStyle(.blue)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.blue.opacity(0.12), in: Capsule())
        .help(L10n.text("row.sharedHelp"))
    }

    // MARK: - Reusable bits

    private func roleBadge(icon: String, label: String) -> some View {
        HStack(spacing: 3) {
            roleIconView(icon: icon, size: 9)
            if label != "Claude" {
                Text(L10n.roleName(label).uppercased())
                    .font(.system(size: 9, weight: .bold))
                    .tracking(0.3)
            }
        }
        .foregroundStyle(roleColor(label))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(roleColor(label).opacity(0.14), in: Capsule())
        .overlay(
            Capsule().strokeBorder(roleColor(label).opacity(0.25), lineWidth: 0.5)
        )
    }

    /// Render a role icon. Asset catalog names (e.g. "ClaudeLogo") render with their
    /// native colors; anything else is treated as an SF Symbol and inherits the parent
    /// `foregroundStyle`.
    @ViewBuilder
    private func roleIconView(icon: String, size: CGFloat) -> some View {
        if NSImage(named: icon) != nil {
            Image(icon)
                .resizable()
                .scaledToFit()
                .frame(width: size + 2, height: size + 2)
        } else {
            Image(systemName: icon)
                .font(.system(size: size))
        }
    }

    private func warningPill(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(color.opacity(0.14), in: Capsule())
    }

    private func roleColor(_ label: String) -> Color {
        switch label {
        case "Front": return Color(nsColor: .systemBlue)
        case "Back":  return Color(nsColor: .systemIndigo)
        case "DB":    return Color(nsColor: .systemBrown)
        case "Cache": return Color(nsColor: .systemGray)
        case "MCP":   return Color(nsColor: .systemPurple)
        case "Claude": return Color(red: 204/255, green: 124/255, blue: 94/255)
        default:      return Color.secondary
        }
    }
}
