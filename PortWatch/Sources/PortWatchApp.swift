import AppKit
import SwiftUI

@main
@MainActor
final class PortWatchApp: NSObject, NSApplicationDelegate {
    private let statusBar = StatusBarController()

    static func main() {
        let app = NSApplication.shared
        let delegate = PortWatchApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusBar.start()
    }

    /// SF Symbol for the menubar label. The eye's fill level follows the project port count;
    /// when an update is available the same fill level is kept but the eye gets a warning badge
    /// (there's no slashed badge variant, so 0 ports shows the outlined badge eye).
    nonisolated static func menuBarIcon(projectPortCount count: Int, hasZombie: Bool, updateAvailable: Bool) -> String {
        let warning = "eye.trianglebadge.exclamationmark"
        if hasZombie {
            return warning
        }
        switch count {
        case 0:     return updateAvailable ? warning : "eye.slash"
        case 1...3: return updateAvailable ? warning : "eye"
        case 4...8: return updateAvailable ? "\(warning).fill" : "eye.fill"
        default:    return warning
        }
    }
}

struct MenuContentView: View {
    @Bindable var monitor: PortMonitor
    @State private var showSettings = false
    @State private var isRefreshing = false
    @State private var updater = UpdateChecker.shared
    @State private var language = LanguageSettings.shared
    @State private var isStoppedCollapsed = true
    /// Measured height of the port list content. Drives the ScrollView's frame height explicitly,
    /// so that expanding a row animates the container smoothly instead of oscillating between
    /// "fits" and "scrolls" states (would trigger scroll-bar flicker — issue #20).
    @State private var portsContentHeight: CGFloat = 0

    /// Scan indicator color: green when healthy, orange while scanning.
    private var scanDotColor: Color {
        isRefreshing ? .orange : .green
    }

    /// App version from Info.plist (CFBundleShortVersionString).
    private var appVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var body: some View {
        Group {
            if showSettings {
                SettingsView(settings: monitor.settings) {
                    showSettings = false
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                mainContent
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showSettings)
        .environment(\.locale, language.locale)
    }

    @ViewBuilder
    private var mainContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header — hero count + live scan indicator
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(monitor.portCount)")
                            .font(.system(size: 22, weight: .bold, design: .monospaced))
                            .foregroundStyle(.primary)
                            .contentTransition(.numericText())
                            .animation(.easeInOut(duration: 0.2), value: monitor.portCount)
                        Text(L10n.text(monitor.portCount == 1 ? "main.openPort.one" : "main.openPort.other"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 5) {
                        // Pulsing dot — green when recently scanned
                        Circle()
                            .fill(scanDotColor)
                            .frame(width: 5, height: 5)
                            .overlay(
                                Circle()
                                    .stroke(scanDotColor.opacity(0.4), lineWidth: 4)
                                    .scaleEffect(isRefreshing ? 1.8 : 1.0)
                                    .opacity(isRefreshing ? 0 : 0.6)
                                    .animation(
                                        isRefreshing
                                            ? .easeOut(duration: 1.0).repeatForever(autoreverses: false)
                                            : .default,
                                        value: isRefreshing
                                    )
                            )
                        if let date = monitor.lastScanDate {
                            Text(isRefreshing
                                 ? L10n.text("main.scanning")
                                 : L10n.text("main.updated", ["time": L10n.timeString(date)]))
                                .font(.system(size: 10))
                                .foregroundStyle(.tertiary)
                                .monospacedDigit()
                        }
                    }
                }
                Spacer()
                Button {
                    Task {
                        isRefreshing = true
                        await monitor.performScan()
                        isRefreshing = false
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isRefreshing ? 360 : 0))
                        .animation(isRefreshing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default, value: isRefreshing)
                        .frame(width: 22, height: 22)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.borderless)
                .disabled(isRefreshing)
                .help(L10n.text("main.refreshHelp"))
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 10)

            // Update banner — persistent (stays until user clicks Update), same card style as kill banner
            if updater.updateAvailable, let version = updater.latestVersion {
                updateBanner(version: version)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            Divider()

            Group {
                let visibleGroups = monitor.groupedEntries(includingIgnored: monitor.settings.showIgnored)
                if visibleGroups.isEmpty && monitor.stoppedGroups.isEmpty {
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.10))
                                .frame(width: 56, height: 56)
                            Image(systemName: "checkmark")
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundStyle(.green)
                        }
                        VStack(spacing: 3) {
                            Text(L10n.text("main.empty.title"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text(L10n.text("main.empty.subtitle"))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                    .transition(.opacity)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(visibleGroups, id: \.id) { group in
                                projectSection(group)
                            }
                            if !monitor.stoppedGroups.isEmpty && monitor.settings.historyEnabled {
                                if !visibleGroups.isEmpty {
                                    Divider().opacity(0.4)
                                }
                                recentlyStoppedSection
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { h in
                            portsContentHeight = h
                        }
                    }
                    // `.fixedSize(vertical:)` lets the ScrollView take the content's intrinsic
                    // height so the MenuBarExtra window grows/shrinks smoothly as rows expand.
                    // Hiding the indicator when content fits inside 600pt prevents the scroll
                    // bar from flashing briefly during the collapse animation (#20).
                    .frame(maxHeight: 600)
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollIndicators(portsContentHeight > 600 ? .automatic : .never)
                }
            }
            // Kill report banner sits on TOP of the ports area as a floating overlay.
            // It does not shift the ports list or the footer.
            .overlay(alignment: .top) {
                if let report = monitor.lastKillReport {
                    killReportBanner(report)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10)
                        .padding(.top, 6)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            Divider().opacity(0.6)

            // Footer — Settings / version / Quit.
            HStack(spacing: 0) {
                FooterButton(icon: "gearshape", label: L10n.text("common.settings")) {
                    showSettings.toggle()
                }
                Spacer()
                if let version = appVersion {
                    Text("v\(version)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                FooterButton(icon: "power", label: L10n.text("common.quit"), tint: .red.opacity(0.85)) {
                    NSApplication.shared.terminate(nil)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .animation(.easeInOut(duration: 0.25), value: monitor.lastKillReport?.message)
        .animation(.easeInOut(duration: 0.25), value: monitor.pendingKillConfirmation?.entry.pid)
    }

    // MARK: - Update banner

    @ViewBuilder
    private func updateBanner(version: String) -> some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(Color.blue)
                .frame(width: 3)
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(.blue)
                    .font(.system(size: 13))
                VStack(alignment: .leading, spacing: 1) {
                    Text(L10n.text("update.available"))
                        .font(.system(size: 11, weight: .semibold))
                    Text("v\(version)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if updater.isDownloading {
                    ProgressView(value: updater.downloadProgress)
                        .frame(width: 70)
                        .controlSize(.mini)
                } else {
                    Button {
                        Task { await updater.performUpdate() }
                    } label: {
                        Text(L10n.text("update.action"))
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.blue)
                    .controlSize(.small)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 7)
        }
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 8).fill(Color.blue.opacity(0.08))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.blue.opacity(0.25), lineWidth: 0.5)
        )
    }

    // MARK: - Kill report banner (overlay)

    @ViewBuilder
    private func killReportBanner(_ report: KillReport) -> some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(report.isError ? Color.red : Color.green)
                .frame(width: 3)
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: report.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .foregroundStyle(report.isError ? .red : .green)
                    .font(.system(size: 12))
                    .padding(.top, 1)
                Text(report.message)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary.opacity(0.9))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Button {
                    withAnimation { monitor.lastKillReport = nil }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.borderless)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
        }
        // Solid base + subtle colored tint on top — fully opaque so ports below don't bleed through.
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(.regularMaterial)
                RoundedRectangle(cornerRadius: 8).fill((report.isError ? Color.red : Color.green).opacity(0.10))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder((report.isError ? Color.red : Color.green).opacity(0.25), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, x: 0, y: 3)
    }

    // MARK: - Project section

    /// Localized heading for a grouping bucket. Proper nouns (projects, apps,
    /// containers, Homebrew) stay as-is; roles and fallback buckets are translated.
    private func groupTitle(_ group: ProjectGroup) -> String {
        switch group.kind {
        case .role:
            return L10n.roleName(group.projectName)
        case .unclassified:
            return L10n.text("grouping.unclassified")
        case .homebrew:
            return L10n.text("grouping.source.homebrew")
        case .system:
            return L10n.text("grouping.source.system")
        case .other:
            return L10n.projectName("Other")
        case .app, .project, .docker, .custom:
            return group.projectName
        }
    }

    @ViewBuilder
    private func projectSection(_ group: ProjectGroup) -> some View {
        let isOther = group.kind == .other || group.kind == .unclassified || group.projectName == "Other"
        // System/Homebrew groups aggregate unrelated daemons; never offer a one-click
        // mass kill for them. Roles are a read-only view as well.
        let canStop = !isOther && ![.role, .system, .homebrew].contains(group.kind) && !group.entries.isEmpty
        let title = groupTitle(group)
        let isKilling = group.entries.contains { monitor.killingPIDs.contains($0.entry.pid) }
        let isCollapsed = monitor.isGroupCollapsed(group)
        // Inspecting only the first entry is sound because `ProjectDetector`
        // keys Docker projects on `docker:<containerID>` — every entry in a
        // single `ProjectGroup` therefore shares the same `dockerContainerID`.
        let isDocker = group.entries.first?.entry.dockerContainerID != nil

        VStack(alignment: .leading, spacing: 6) {
            // Project header — cleaner, more breathing room
            HStack(spacing: 8) {
                Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 12)
                    .animation(.easeInOut(duration: 0.15), value: isCollapsed)
                    .help(L10n.text(isCollapsed ? "grouping.expandHelp" : "grouping.collapseHelp"))

                if isDocker {
                    Image("DockerLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 17, height: 17)
                        .help(L10n.text("common.dockerContainer"))
                } else if let bundlePath = group.bundlePath, group.kind == .app {
                    // Real icon of the owning app (also covers CLI helpers launched by it).
                    Image(nsImage: NSWorkspace.shared.icon(forFile: bundlePath))
                        .resizable()
                        .scaledToFit()
                        .frame(width: 17, height: 17)
                } else if let icon = groupIcon(group.kind) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 17, height: 17)
                }

                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isOther ? .secondary : .primary)

                Text("\(group.entries.count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.10), in: Capsule())

                if group.kind == .custom, let id = group.customListID,
                   let list = monitor.settings.customLists.first(where: { $0.id == id }) {
                    Button {
                        monitor.promptDeleteCustomList(list)
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                            .frame(width: 20, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .help(L10n.text("row.membershipDelete"))
                }

                Spacer()

                if canStop {
                    if isKilling {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 16, height: 16)
                    } else {
                        HoverButton(
                            icon: "power.circle.fill",
                            color: .red.opacity(0.85),
                            size: .system(size: 16),
                            help: L10n.text("main.stopProjectHelp", ["project": title])
                        ) {
                            guard monitor.confirmStopProjectIfNeeded(group) else { return }
                            Task { await monitor.stopProject(group) }
                        }
                    }
                }
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) {
                    monitor.toggleGroupCollapsed(group)
                }
            }

            // Port entries
            if !isCollapsed {
                VStack(spacing: 6) {
                    ForEach(group.entries) { display in
                        portRow(display)
                            .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    }
                }
            }
        }
    }

    private func groupIcon(_ kind: PortGroupKind) -> String? {
        switch kind {
        case .app: return "app.fill"
        case .project: return "folder.fill"
        case .docker: return nil
        case .homebrew: return "mug.fill"
        case .system: return "gearshape.fill"
        case .other, .unclassified: return nil
        case .role: return "tag.fill"
        case .custom: return "list.bullet"
        }
    }

    // MARK: - Recently stopped section

    @ViewBuilder
    private var recentlyStoppedSection: some View {
        let groups = monitor.stoppedGroups

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: isStoppedCollapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 12)
                    .animation(.easeInOut(duration: 0.15), value: isStoppedCollapsed)

                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    withAnimation { monitor.snapshotStore.clearAll() }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "trash")
                            .font(.system(size: 9))
                        Text(L10n.text("common.clear"))
                            .font(.system(size: 10))
                    }
                    .foregroundStyle(.tertiary)
                }
                .buttonStyle(.borderless)
                .help(L10n.text("main.clearHistoryHelp"))
            }
            .contentShape(Rectangle())
            .onTapGesture {
                withAnimation(.easeInOut(duration: 0.2)) { isStoppedCollapsed.toggle() }
            }

            if !isStoppedCollapsed {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(groups) { group in
                        stoppedProjectSection(group)
                    }
                }
            }
        }
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    @ViewBuilder
    private func stoppedProjectSection(_ group: StoppedProjectGroup) -> some View {
        let projectLaunching = group.snapshots.contains { monitor.launchingSnapshotIDs.contains($0.id) }
        let isDocker = group.projectKey.hasPrefix("docker:")

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if isDocker {
                    Image("DockerLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 17, height: 17)
                        .opacity(0.7)
                        .help(L10n.text("common.dockerContainer"))
                }

                Text(L10n.projectName(group.projectName))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)

                Text("\(group.snapshots.count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.10), in: Capsule())

                Spacer()

                if projectLaunching {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 16, height: 16)
                } else {
                    HoverButton(
                        icon: "play.circle.fill",
                        color: .green.opacity(0.95),
                        size: .system(size: 16),
                        help: L10n.text(
                            group.snapshots.count == 1 ? "main.restartProjectHelp.one" : "main.restartProjectHelp.other",
                            ["count": "\(group.snapshots.count)", "project": L10n.projectName(group.projectName)]
                        )
                    ) {
                        let key = group.projectKey
                        Task { await monitor.startProject(projectKey: key) }
                    }
                }
            }
            .padding(.vertical, 2)

            VStack(spacing: 6) {
                ForEach(group.snapshots) { snap in
                    stoppedRow(snap)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
        }
    }

    @ViewBuilder
    private func stoppedRow(_ snap: LaunchSnapshot) -> some View {
        StoppedRowView(
            snap: snap,
            isLaunching: monitor.launchingSnapshotIDs.contains(snap.id),
            onStart: { Task { await monitor.startSnapshot(snap) } },
            onForget: { withAnimation { monitor.snapshotStore.remove(id: snap.id) } }
        )
    }

    // MARK: - Port row

    @ViewBuilder
    private func portRow(_ display: PortEntryDisplay) -> some View {
        let isPending = monitor.pendingKillConfirmation?.entry.pid == display.entry.pid
            && monitor.pendingKillConfirmation?.entry.port == display.entry.port
        PortRowView(
            display: display,
            isKilling: monitor.killingPIDs.contains(display.entry.pid),
            isConflict: monitor.conflictPorts.contains(display.entry.port),
            isPendingConfirmation: isPending,
            isIgnored: display.isIgnored,
            isShared: monitor.isSharedService(display),
            membershipOptions: monitor.membershipOptions(for: display),
            hasManualMembership: monitor.hasManualMembership(display),
            settings: monitor.settings,
            onKill: {
                if display.entry.projectName == "Other" || monitor.isSharedService(display) {
                    monitor.pendingKillConfirmation = display
                } else {
                    Task { await monitor.stopPort(display) }
                }
            },
            onOpen: {
                if let url = URL(string: display.entry.localhostURLString) {
                    NSWorkspace.shared.open(url)
                }
            },
            onConfirmKill: {
                let d = display
                monitor.pendingKillConfirmation = nil
                Task { await monitor.stopPort(d) }
            },
            onCancelKill: {
                monitor.pendingKillConfirmation = nil
            },
            onIgnore: {
                let name = display.entry.processName
                Task { await monitor.ignoreProcess(named: name) }
            },
            onUnignore: {
                let name = display.entry.processName
                Task { await monitor.unignoreProcess(named: name) }
            },
            onToggleMembership: { groupID in
                monitor.toggleMembership(groupID: groupID, for: display)
            },
            onResetMembership: {
                monitor.resetMembership(for: display)
            },
            onCreateCustomList: {
                monitor.promptCreateCustomList(assigning: display)
            },
            onSetRole: { role in
                monitor.setManualRole(role, for: display)
            },
            onResetRole: {
                monitor.setManualRole(nil, for: display)
            }
        )
    }

}

// MARK: - Footer Button

/// Footer button with icon + label and a subtle hover background.
/// Note: the old `warningBadges`/`iconBadge`/`roleColor`/`statusColor` helpers were
/// intentionally removed in this branch — they now live inside `PortRowView`.
struct FooterButton: View {
    let icon: String
    let label: String
    var tint: Color = .secondary
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(tint.opacity(isHovered ? 0.12 : 0))
            )
            .contentShape(RoundedRectangle(cornerRadius: 5))
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

// MARK: - Hover Button

// MARK: - Stopped row view

/// Single "Recently stopped" card. Mirrors `PortRowView`'s hover pattern: the launch /
/// forget buttons reveal themselves only when the row is hovered, while the captured-ago
/// timestamp takes that slot at rest. Keeps the visual density low so dozens of snapshots
/// remain scannable.
struct StoppedRowView: View {
    let snap: LaunchSnapshot
    let isLaunching: Bool
    let onStart: () -> Void
    let onForget: () -> Void

    @State private var isHovered = false

    var body: some View {
        let accent = StoppedRowStyle.roleColor(snap.roleLabel)

        HStack(spacing: 0) {
            Rectangle()
                .fill(accent.opacity(0.35))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .center, spacing: 10) {
                    // Port number in tertiary so it reads as "dormant" at a glance and
                    // can't be mistaken for an actively listening port.
                    Text(String(snap.port))
                        .font(.system(size: 16, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)

                    if let label = snap.roleLabel, let icon = snap.roleIcon {
                        StoppedRowStyle.roleBadge(icon: icon, label: label)
                    }

                    Spacer(minLength: 6)

                    if isLaunching {
                        ProgressView()
                            .controlSize(.mini)
                            .frame(width: 14, height: 14)
                    } else if isHovered {
                        actionsCluster
                            .transition(.opacity)
                    } else {
                        capturedPill
                            .transition(.opacity)
                    }
                }

                HStack(spacing: 6) {
                    Text(snap.processName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                    if !snap.commandSummary.isEmpty && snap.commandSummary != snap.processName {
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text(snap.commandSummary)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .help(snap.commandSummary)
                    }
                    Spacer(minLength: 6)
                    if !snap.shortCwd.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "folder")
                                .font(.system(size: 9))
                            Text(snap.shortCwd)
                                .font(.system(size: 10))
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                        .foregroundStyle(.tertiary)
                        .help(snap.cwd)
                    }
                }
            }
            .padding(.vertical, 8)
            .padding(.leading, 12)
            .padding(.trailing, 10)
        }
        .background(Color.primary.opacity(0.02), in: RoundedRectangle(cornerRadius: 8))
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(Color.secondary.opacity(0.18), style: StrokeStyle(lineWidth: 0.5, dash: [3, 2]))
        )
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
    }

    private var capturedPill: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 9))
            Text(snap.capturedAgo)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
        }
        .foregroundStyle(.tertiary)
    }

    private var actionsCluster: some View {
        HStack(spacing: 8) {
            Button(action: onStart) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(.green)
            }
            .buttonStyle(.borderless)
            .help(L10n.text("stopped.launchHelp", ["command": snap.commandSummary, "cwd": snap.shortCwd]))

            Button(action: onForget) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.borderless)
            .help(L10n.text("stopped.forgetHelp"))
        }
    }
}

// MARK: - Stopped row styling

/// Role badges/colors for the "Recently stopped" section — mirrors the styling inside
/// `PortRowView` so running and stopped rows feel like siblings, just dimmed. Extracted
/// as a namespaced helper so it can be reused across the top-level views without leaking
/// into public API.
enum StoppedRowStyle {
    static func roleColor(_ label: String?) -> Color {
        switch label {
        case "Front":  return Color(nsColor: .systemBlue)
        case "Back":   return Color(nsColor: .systemIndigo)
        case "DB":     return Color(nsColor: .systemBrown)
        case "Cache":  return Color(nsColor: .systemGray)
        case "MCP":    return Color(nsColor: .systemPurple)
        case "Claude": return Color(red: 204/255, green: 124/255, blue: 94/255)
        default:       return Color.secondary
        }
    }

    @ViewBuilder
    static func roleBadge(icon: String, label: String) -> some View {
        let color = roleColor(label)
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9))
            Text(L10n.roleName(label).uppercased())
                .font(.system(size: 9, weight: .bold))
                .tracking(0.3)
        }
        .foregroundStyle(color.opacity(0.75))
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(color.opacity(0.10), in: Capsule())
        .overlay(
            Capsule().strokeBorder(color.opacity(0.18), lineWidth: 0.5)
        )
    }
}

struct HoverButton: View {
    let icon: String
    let color: Color
    var size: Font = .caption2
    var help: String = ""
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(size)
                .foregroundStyle(color.opacity(isHovered ? 1.0 : 0.5))
                .scaleEffect(isHovered ? 1.2 : 1.0)
                .animation(.easeInOut(duration: 0.15), value: isHovered)
        }
        .buttonStyle(.borderless)
        .help(help)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
