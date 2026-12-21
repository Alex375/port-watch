import AppKit
import Foundation
import SwiftUI

@MainActor
@Observable
final class PortMonitor {
    var entries: [PortEntryDisplay] = []
    /// Entries whose process name matches the user's "Ignored processes" list.
    /// Kept separate from `entries` so they never reach fleet collapsing, conflict
    /// detection or notifications — they exist solely so the UI can opt-in to
    /// showing them via the "Show ignored" toggle (issue #26).
    var ignoredEntries: [PortEntryDisplay] = []
    var lastScanDate: Date? = nil

    var portCount: Int { entries.count }

    /// Port count excluding "Other" — used for menubar icon state.
    var projectPortCount: Int {
        entries.filter { $0.entry.projectName != "Other" }.count
    }

    /// Whether any *project* entry is a confirmed zombie — used for menubar icon.
    /// "Other" is excluded to avoid alarms on system-level sockets the user cannot act on.
    var hasZombie: Bool {
        entries.contains { $0.isZombie && $0.entry.projectName != "Other" }
    }

    /// Number of consecutive scans a `(pid, port)` must remain in `CLOSE_WAIT` before being flagged as a zombie.
    nonisolated static let zombieConfirmationScans = 3

    /// Split entries into (visible, ignored) buckets. `ignored` must be pre-lowercased.
    /// Pure function — exposed for unit testing the "Show ignored" toggle wiring.
    nonisolated static func partitionIgnoredProcesses(
        _ entries: [PortEntry],
        ignored: Set<String>
    ) -> (visible: [PortEntry], ignored: [PortEntry]) {
        guard !ignored.isEmpty else { return (entries, []) }
        var visible: [PortEntry] = []
        var hidden: [PortEntry] = []
        for e in entries {
            if ignored.contains(e.processName.lowercased()) {
                hidden.append(e)
            } else {
                visible.append(e)
            }
        }
        return (visible, hidden)
    }

    /// Pure helper backing the right-click "Ignore" action. Returns the ignore list with
    /// `processName` appended — trimmed and lowercased to match `partitionIgnoredProcesses`'
    /// case-insensitive comparison, and the settings UI's own `commitKeyword` normalisation.
    /// Returns the list unchanged when the name is blank or already present, so repeated
    /// right-clicks (or ignoring a fleet that shares a name) never create duplicates.
    /// `nonisolated` + pure so the unit suite can exercise it without a live monitor.
    nonisolated static func addingIgnoredProcess(_ processName: String, to ignored: [String]) -> [String] {
        let name = processName.trimmingCharacters(in: .whitespaces).lowercased()
        guard !name.isEmpty, !ignored.contains(name) else { return ignored }
        return ignored + [name]
    }

    var groupedEntries: [ProjectGroup] {
        groupedEntries(includingIgnored: false)
    }

    /// Group entries for the popover using the selected display mode.
    /// Pass `includingIgnored: true` to fold the (normally hidden) `ignoredEntries`
    /// into the result. In the default source view one listener may appear in several
    /// lists through manual memberships; `entries` and `portCount` still hold it once.
    func groupedEntries(includingIgnored: Bool) -> [ProjectGroup] {
        let allDisplays = includingIgnored ? entries + ignoredEntries : entries
        return PortGrouping.groups(
            for: allDisplays,
            mode: settings.listDisplayMode,
            manualMemberships: settings.manualMemberships,
            customLists: settings.customLists,
            sortMode: settings.groupSortMode
        )
    }

    func isGroupCollapsed(_ group: ProjectGroup) -> Bool {
        settings.collapsedGroups.contains(group.id)
    }

    func toggleGroupCollapsed(_ group: ProjectGroup) {
        if let index = settings.collapsedGroups.firstIndex(of: group.id) {
            settings.collapsedGroups.remove(at: index)
        } else {
            settings.collapsedGroups.append(group.id)
        }
    }

    func membershipOptions(for display: PortEntryDisplay) -> [PortMembershipOption] {
        PortGrouping.membershipOptions(
            for: display,
            among: entries + ignoredEntries,
            manualMemberships: settings.manualMemberships,
            customLists: settings.customLists
        )
    }

    /// Creates a user-defined source list. When invoked from a port row it
    /// also assigns that service to the new list right away.
    @discardableResult
    func createCustomList(named rawTitle: String, assigning display: PortEntryDisplay? = nil) -> PortCustomList? {
        let title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let list: PortCustomList
        if let existing = settings.customLists.first(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
            list = existing
        } else {
            list = PortCustomList(id: UUID().uuidString, title: title)
            settings.customLists.append(list)
        }
        if let display {
            let groupID = "custom:\(list.id)"
            let key = PortGrouping.serviceKey(for: display.entry)
            let current = settings.manualMemberships[key] ?? [PortGrouping.source(for: display.entry).id]
            if !current.contains(groupID) {
                settings.manualMemberships[key] = current + [groupID]
            }
        }
        return list
    }

    /// Deletes a custom list and strips it from every service rule. Services
    /// left with no manual destinations return to automatic attribution.
    func deleteCustomList(id: String) {
        settings.customLists.removeAll { $0.id == id }
        settings.manualMemberships = PortGrouping.deletingCustomList(
            id: id,
            manualMemberships: settings.manualMemberships
        )
    }

    func promptCreateCustomList(assigning display: PortEntryDisplay? = nil) {
        let alert = NSAlert()
        alert.messageText = L10n.text("grouping.newListTitle")
        alert.informativeText = L10n.text("grouping.newListPrompt")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        field.placeholderString = L10n.text("grouping.newListPlaceholder")
        alert.accessoryView = field
        alert.addButton(withTitle: L10n.text("grouping.create"))
        alert.addButton(withTitle: L10n.text("common.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        _ = createCustomList(named: field.stringValue, assigning: display)
    }

    func promptDeleteCustomList(_ list: PortCustomList) {
        let alert = NSAlert()
        alert.messageText = L10n.text("grouping.deleteListTitle", ["name": list.title])
        alert.informativeText = L10n.text("grouping.deleteListPrompt")
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.text("grouping.delete"))
        alert.addButton(withTitle: L10n.text("common.cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        deleteCustomList(id: list.id)
    }

    /// Whole-group stop is destructive; custom lists and groups containing shared
    /// services require explicit confirmation just like stopping a shared row.
    func confirmStopProjectIfNeeded(_ group: ProjectGroup) -> Bool {
        let shared = group.entries.contains { isSharedService($0) }
        guard group.kind == .custom || shared else { return true }
        let alert = NSAlert()
        alert.messageText = L10n.text("grouping.stopGroupTitle", ["name": group.projectName])
        alert.informativeText = L10n.text("grouping.stopGroupPrompt", ["count": "\(group.entries.count)"])
        alert.alertStyle = .warning
        alert.addButton(withTitle: L10n.text("grouping.stopGroupConfirm"))
        alert.addButton(withTitle: L10n.text("common.cancel"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Assigns (or clears, with nil) an explicit role for this service.
    func setManualRole(_ role: String?, for display: PortEntryDisplay) {
        let key = PortGrouping.serviceKey(for: display.entry)
        if let role {
            settings.manualRoles[key] = role
        } else {
            settings.manualRoles.removeValue(forKey: key)
        }
        entries = entries.map(applyingManualRole)
        ignoredEntries = ignoredEntries.map(applyingManualRole)
    }

    /// Watches a port for a short grace period after its process was killed.
    /// launchd/Homebrew KeepAlive services can respawn between two scans, which used
    /// to produce alternating failure/success reports. Searches both visible and
    /// ignored rows so stopping a revealed ignored daemon is verified as well.
    private func waitForRelaunchedListener(onPort port: UInt16) async -> PortEntryDisplay? {
        func listener() -> PortEntryDisplay? {
            (entries + ignoredEntries).first(where: { $0.entry.port == port })
        }
        if let existing = listener() { return existing }
        let started = ContinuousClock.now
        while ContinuousClock.now - started < .seconds(3) {
            try? await Task.sleep(for: .milliseconds(200))
            if PortScanner.isPortListening(port) {
                await performScan()
                if let relaunched = listener() { return relaunched }
            }
        }
        return nil
    }

    private func applyingManualRole(_ display: PortEntryDisplay) -> PortEntryDisplay {
        var copy = display
        copy.manualRoleLabel = settings.manualRoles[PortGrouping.serviceKey(for: display.entry)]
        return copy
    }

    func toggleMembership(groupID: String, for display: PortEntryDisplay) {
        settings.manualMemberships = PortGrouping.togglingMembership(
            groupID: groupID,
            for: display,
            manualMemberships: settings.manualMemberships
        )
    }

    func resetMembership(for display: PortEntryDisplay) {
        settings.manualMemberships = PortGrouping.resettingMembership(
            for: display,
            manualMemberships: settings.manualMemberships
        )
    }

    func isSharedService(_ display: PortEntryDisplay) -> Bool {
        PortGrouping.isShared(display.entry, manualMemberships: settings.manualMemberships)
    }

    func hasManualMembership(_ display: PortEntryDisplay) -> Bool {
        settings.manualMemberships[PortGrouping.serviceKey(for: display.entry)] != nil
    }

    /// Last kill result — shown to the user, never swallowed.
    var lastKillReport: KillReport? = nil

    /// Auto-dismiss task for the kill report banner.
    private var killReportDismissTask: Task<Void, Never>?

    /// Pending kill that requires confirmation (e.g. "Other" processes).
    var pendingKillConfirmation: PortEntryDisplay? = nil

    /// PIDs currently being killed — drives the loading spinner in UI.
    var killingPIDs: Set<Int32> = []

    /// Ports with multiple listeners — potential conflict.
    var conflictPorts: Set<UInt16> = []

    let settings = AppSettings.shared
    let snapshotStore = SnapshotStore.shared

    /// PIDs / snapshot ids currently being launched — drives the spinner in the
    /// "Recently stopped" section rows.
    var launchingSnapshotIDs: Set<String> = []

    /// Groups of recently-killed processes that can be relaunched, sorted most-recent-first.
    var stoppedGroups: [StoppedProjectGroup] {
        snapshotStore.groupedByProject()
    }

    private var previousSamples: [Int32: CPUSample] = [:]
    private var knownPorts: Set<UInt16> = []
    private var previousConflicts: Set<UInt16> = []
    private var scanTask: Task<Void, Never>? = nil

    /// Monotonic token bumped at the synchronous start of every `performScan`. A scan only
    /// commits its results if it is still the latest when it resumes from the detached
    /// port-scan `await`; an older, slower scan that was overtaken (e.g. a scheduled scan
    /// in flight when the user right-clicks Ignore, or runs Stop/Refresh) bails instead of
    /// clobbering the newer scan's fresh state. Prevents transient flicker and stale
    /// notifications from overlapping scans. Only mutated on the `@MainActor`.
    private var scanGeneration = 0

    /// Streak counter per `(pid, port)` for `CLOSE_WAIT` sockets.
    /// Reset to 0 when the socket leaves `CLOSE_WAIT` or disappears.
    private var closeWaitStreaks: [String: Int] = [:]

    nonisolated static func streakKey(pid: Int32, port: UInt16) -> String {
        "\(pid)-\(port)"
    }

    /// Advance the zombie streak for one scan.
    /// Returns the new streak value (0 if the socket isn't a zombie candidate) and whether it's a confirmed zombie.
    /// Exposed for unit testing.
    nonisolated static func advanceZombieStreak(
        tcpState: TCPState,
        previousStreak: Int,
        threshold: Int = zombieConfirmationScans
    ) -> (streak: Int, isZombie: Bool) {
        guard tcpState.isZombieCandidate else { return (0, false) }
        let streak = previousStreak + 1
        return (streak, streak >= threshold)
    }

    // MARK: - Worker fleet collapsing

    /// Collapse worker fleets: on each port, if multiple PIDs share an ancestry relationship
    /// (via `ppid`), they are merged into a single display representing the master, with
    /// `workerCount`, `workerPIDs`, aggregated CPU/RAM, and zombie propagation.
    ///
    /// Motivation: Python `multiprocessing.spawn`, gunicorn, uvicorn, Node cluster, nginx, etc.
    /// all fork a master that opens the listening socket; children inherit the FD. Prior to this
    /// fix these were misreported as port conflicts (issue #17).
    nonisolated static func collapseFleets(_ displays: [PortEntryDisplay]) -> [PortEntryDisplay] {
        let byPort = Dictionary(grouping: displays) { $0.entry.port }
        var result: [PortEntryDisplay] = []
        for (_, entries) in byPort {
            if entries.count == 1 {
                result.append(entries[0])
                continue
            }
            let fleets = partitionIntoFleets(entries)
            for fleet in fleets {
                if fleet.count == 1 {
                    result.append(fleet[0])
                } else {
                    result.append(mergeFleet(fleet))
                }
            }
        }
        return result.sorted { $0.entry.port < $1.entry.port }
    }

    /// Partition entries on the same port into connected components based on `ppid` links.
    /// Uses union-find: two entries are in the same fleet if one's `ppid` matches another's `pid`
    /// (direct parent/child), transitively covering multi-level ancestry within the same port set.
    nonisolated static func partitionIntoFleets(_ entries: [PortEntryDisplay]) -> [[PortEntryDisplay]] {
        guard !entries.isEmpty else { return [] }
        var parent: [Int32: Int32] = [:]
        for e in entries { parent[e.entry.pid] = e.entry.pid }

        func find(_ x: Int32) -> Int32 {
            var node = x
            while let p = parent[node], p != node { node = p }
            var cur = x
            while let p = parent[cur], p != node {
                parent[cur] = node
                cur = p
            }
            return node
        }
        func union(_ a: Int32, _ b: Int32) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[ra] = rb }
        }

        let pidSet = Set(entries.map { $0.entry.pid })
        for e in entries where pidSet.contains(e.entry.ppid) && e.entry.ppid != 0 {
            union(e.entry.pid, e.entry.ppid)
        }

        let groups = Dictionary(grouping: entries) { find($0.entry.pid) }
        return Array(groups.values)
    }

    /// Merge a fleet into a single display. Master = the entry whose `ppid` is NOT in the fleet
    /// (i.e. whose parent lives outside this group, or is 0). Ties are broken by lowest PID so
    /// the same master is picked across consecutive scans, keeping the row's `id` stable
    /// (otherwise `PortRowView.isExpanded` state would reset each refresh).
    nonisolated static func mergeFleet(_ fleet: [PortEntryDisplay]) -> PortEntryDisplay {
        precondition(!fleet.isEmpty)
        let pidSet = Set(fleet.map { $0.entry.pid })
        let sortedByPid = fleet.sorted { $0.entry.pid < $1.entry.pid }
        let master = sortedByPid.first { !pidSet.contains($0.entry.ppid) }
            ?? sortedByPid[0]
        let workers = fleet.filter { $0.entry.pid != master.entry.pid }

        let cpuSamples = fleet.compactMap(\.cpuPercent)
        let cpuPercent: Double? = cpuSamples.isEmpty ? nil : cpuSamples.reduce(0, +)
        let totalRAM = fleet.reduce(UInt64(0)) { $0 + $1.entry.residentMemoryBytes }
        let anyZombie = fleet.contains { $0.isZombie }

        return PortEntryDisplay(
            entry: master.entry,
            cpuPercent: cpuPercent,
            isZombie: anyZombie,
            workerCount: workers.count,
            workerPIDs: workers.map { $0.entry.pid },
            aggregatedMemoryBytes: totalRAM
        )
    }

    /// Local NSEvent monitor token for the ⌘I "show ignored" hotkey. The
    /// production `PortMonitor` is owned by the App's `@State` and lives for
    /// the full app lifetime, but tests instantiate transient monitors — we
    /// remove the monitor on `deinit` so those instances don't leak handlers.
    /// Marked `nonisolated(unsafe)` so the non-isolated `deinit` can read it;
    /// the only writers are `init` and `installShowIgnoredHotkey`, both
    /// `@MainActor`, so there's no real concurrency on this storage.
    nonisolated(unsafe) private var showIgnoredHotkeyMonitor: Any?

    init() {
        startScanning()
        installShowIgnoredHotkey()
    }

    deinit {
        if let monitor = showIgnoredHotkeyMonitor {
            NSEvent.removeMonitor(monitor)
        }
    }

    /// Install a process-local key-down monitor that toggles `AppSettings.showIgnored`
    /// on ⌘I. We use NSEvent rather than SwiftUI's `.keyboardShortcut` because the
    /// `MenuBarExtra .window` panel often doesn't place hidden Buttons in the key
    /// responder chain. ⌘I normally collides with the system "Italic" shortcut, so we
    /// skip the intercept whenever an `NSText`-derived first responder (any TextField
    /// or TextView) has focus — Cocoa then handles italic as usual on its plain text,
    /// which is a no-op visually but keeps text editing predictable.
    private func installShowIgnoredHotkey() {
        guard showIgnoredHotkeyMonitor == nil else { return }
        showIgnoredHotkeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            guard mods == [.command],
                  event.charactersIgnoringModifiers?.lowercased() == "i" else {
                return event
            }
            // Don't steal ⌘I from text editing surfaces.
            if event.window?.firstResponder is NSText {
                return event
            }
            Task { @MainActor in
                withAnimation { AppSettings.shared.showIgnored.toggle() }
            }
            return nil // consume — popover-level ⌘I toggles ignored visibility
        }
    }

    func startScanning() {
        guard scanTask == nil else { return }
        scanTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.performScan()
                let interval = await AppSettings.shared.refreshInterval
                try? await Task.sleep(for: .seconds(interval))
            }
        }
    }

    func stopScanning() {
        scanTask?.cancel()
        scanTask = nil
    }

    func performScan() async {
        // Claim a generation synchronously, before the first suspension, so a later scan
        // that starts while we're awaiting the detached port scan supersedes us.
        scanGeneration &+= 1
        let myGeneration = scanGeneration

        let kw = PortScanner.RoleKeywords(
            front: settings.frontKeywords,
            back: settings.backKeywords,
            db: settings.dbKeywords,
            dbProc: settings.dbProcessNames,
            mcp: settings.mcpKeywords,
            claude: settings.claudeKeywords
        )
        let ignoredLowercased = Set(settings.ignoredProcesses.map { $0.lowercased() })
        let partitioned = await Task.detached(priority: .utility) {
            let all = PortScanner.scanAllPorts(keywords: kw)
            return Self.partitionIgnoredProcesses(all, ignored: ignoredLowercased)
        }.value
        // A newer scan started while we were off-actor — let it own the UI state and
        // notifications. Committing our older snapshot here would clobber it (flicker).
        guard scanGeneration == myGeneration else { return }
        let rawEntries = partitioned.visible
        let rawIgnored = partitioned.ignored

        let now = Date()
        var displayEntries: [PortEntryDisplay] = []
        var newSamples: [Int32: CPUSample] = [:]
        var newStreaks: [String: Int] = [:]

        for entry in rawEntries {
            var cpuPercent: Double? = nil
            if let prev = previousSamples[entry.pid] {
                let deltaCPU = entry.totalCPUTimeNs.subtractingReportingOverflow(prev.totalCPUTimeNs)
                if !deltaCPU.overflow {
                    let deltaWall = now.timeIntervalSince(prev.wallTime)
                    if deltaWall > 0 {
                        cpuPercent = (Double(deltaCPU.partialValue) / (deltaWall * 1_000_000_000)) * 100.0
                    }
                }
            }
            newSamples[entry.pid] = CPUSample(
                pid: entry.pid,
                totalCPUTimeNs: entry.totalCPUTimeNs,
                wallTime: now
            )

            let key = Self.streakKey(pid: entry.pid, port: entry.port)
            let result = Self.advanceZombieStreak(
                tcpState: entry.tcpState,
                previousStreak: closeWaitStreaks[key] ?? 0
            )
            if result.streak > 0 { newStreaks[key] = result.streak }

            displayEntries.append(PortEntryDisplay(entry: entry, cpuPercent: cpuPercent, isZombie: result.isZombie))
        }

        // Collapse worker fleets (Python multiprocessing, gunicorn workers, nginx workers, …)
        // into a single display row per family. Rows with unrelated PIDs on the same port
        // survive as separate entries and are flagged as real conflicts below.
        displayEntries = Self.collapseFleets(displayEntries)

        // Detect port conflicts *after* collapse: a real conflict is multiple unrelated families
        // on the same port (not a master + its workers).
        var portCounts: [UInt16: Int] = [:]
        for d in displayEntries {
            portCounts[d.entry.port, default: 0] += 1
        }
        let newConflicts = Set(portCounts.filter { $0.value > 1 }.keys)
        self.conflictPorts = newConflicts

        // Notifications
        do {
            let currentPorts = Set(rawEntries.map(\.port))

            // New ports
            if !knownPorts.isEmpty {
                let newPorts = currentPorts.subtracting(knownPorts)
                for port in newPorts {
                    if let entry = rawEntries.first(where: { $0.port == port }) {
                        let isProject = entry.projectName != "Other"
                        if settings.shouldNotifyNewPort(isProject: isProject) {
                            NotificationManager.shared.notifyNewPort(
                                port: port, processName: entry.processName, projectName: entry.projectName)
                        }
                    }
                }
            }

            // New conflicts
            let freshConflicts = newConflicts.subtracting(previousConflicts)
            for port in freshConflicts {
                let conflictEntries = rawEntries.filter { $0.port == port }
                let hasProject = conflictEntries.contains { $0.projectName != "Other" }
                if settings.shouldNotifyConflict(hasProject: hasProject) {
                    let names = conflictEntries.map(\.processName)
                    NotificationManager.shared.notifyPortConflict(port: port, processNames: names)
                }
            }

            self.previousConflicts = newConflicts
            self.knownPorts = currentPorts
        }

        self.entries = displayEntries.map(applyingManualRole)
        // Ignored entries are surfaced as plain displays — no CPU sampling, no
        // zombie streaks, no fleet collapsing. The user opted them out of the
        // main view; they exist purely so the "Show ignored" toggle has rows
        // to render. Keeping them light avoids bloating the CPU sample map and
        // zombie streak dictionaries with PIDs the user explicitly silenced.
        // The `isIgnored` flag is stamped here so `PortRowView` can branch in
        // O(1) without the UI having to scan the bucket per row.
        self.ignoredEntries = rawIgnored.map { entry in
            applyingManualRole(PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false, isIgnored: true))
        }
        self.previousSamples = newSamples
        self.closeWaitStreaks = newStreaks
        self.lastScanDate = now
    }

    /// Set the kill report and schedule auto-dismiss after 4 seconds.
    private func setKillReport(_ report: KillReport?) {
        killReportDismissTask?.cancel()
        lastKillReport = report
        guard report != nil else { return }
        killReportDismissTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            withAnimation { lastKillReport = nil }
        }
    }

    // MARK: - Ignore list (right-click on a port row)

    /// Add a process name to the user's "Ignored processes" list straight from a port row's
    /// context menu, then rescan so the row drops out of the main view (or, when "Show ignored"
    /// is on, flips to its dimmed/ignored styling) without waiting for the next poll tick.
    /// No-op when the name is blank or already ignored.
    ///
    /// `rescan` defaults to a full `performScan`; it's injectable so the unit suite can pass
    /// a no-op and assert the settings mutation without spinning a live, machine-dependent
    /// libproc scan.
    func ignoreProcess(named processName: String, rescan: (() async -> Void)? = nil) async {
        let updated = Self.addingIgnoredProcess(processName, to: settings.ignoredProcesses)
        guard updated != settings.ignoredProcesses else { return }
        settings.ignoredProcesses = updated
        if let rescan { await rescan() } else { await performScan() }
    }

    /// Remove a process name from the ignored list — the inverse action offered on rows
    /// already surfaced via the "Show ignored" toggle. Matches the stored (lowercased) form
    /// and rescans so the row immediately returns to normal monitoring. `rescan` is
    /// injectable for the same reason as `ignoreProcess`.
    func unignoreProcess(named processName: String, rescan: (() async -> Void)? = nil) async {
        let name = processName.trimmingCharacters(in: .whitespaces).lowercased()
        guard settings.ignoredProcesses.contains(name) else { return }
        settings.ignoredProcesses.removeAll { $0 == name }
        if let rescan { await rescan() } else { await performScan() }
    }

    // MARK: - Stop (kill + snapshot)

    /// Route a shutdown through `docker stop` if a container id is provided, otherwise
    /// fall through to the SIGTERM → SIGKILL sequence. `nonisolated` so it can run in a
    /// detached task. Preserves the `KillResult` shape so the existing report-building
    /// code downstream stays untouched.
    nonisolated static func shutdownOne(
        pid: Int32, port: UInt16, processName: String, dockerContainerID: String?
    ) async -> PortScanner.KillResult {
        if let id = dockerContainerID, !id.isEmpty {
            let r = await ProcessLauncher.stopDockerContainer(id: id, processName: processName)
            return PortScanner.KillResult(
                pid: pid, port: port, processName: processName,
                success: r.success, error: r.error
            )
        }
        return await PortScanner.killProcess(pid: pid, port: port, processName: processName)
    }

    /// Stop the process behind a port row — kills, verifies the process is gone, and only
    /// then saves a restart snapshot. If the kill fails or the process is still alive, no
    /// snapshot is recorded (the row will still appear in the live list on the next scan).
    /// If the row is a worker fleet, master + workers are killed in parallel and aggregated
    /// in a single banner message. Docker-backed rows route through `docker stop` instead.
    func stopPort(_ display: PortEntryDisplay) async {
        setKillReport(nil)

        let master = display.entry
        // Capture the snapshot in memory BEFORE the kill (argv / env / cwd need to be read
        // off the live process) but only persist it below once the kill is confirmed.
        let pendingSnapshot = master.toSnapshot()

        // Worker PIDs are only relevant for native fleets — for docker, the daemon process
        // owns the port and `docker stop` is a single operation.
        let containerID = master.dockerContainerID
        let workerPIDs = (containerID?.isEmpty == false) ? [] : display.workerPIDs
        let allPIDs = [master.pid] + workerPIDs
        for pid in allPIDs { killingPIDs.insert(pid) }

        let masterPid = master.pid
        let masterPort = master.port
        let masterName = master.processName

        let results = await Task.detached(priority: .userInitiated) {
            await withTaskGroup(of: PortScanner.KillResult.self) { group in
                group.addTask {
                    await Self.shutdownOne(
                        pid: masterPid, port: masterPort,
                        processName: masterName, dockerContainerID: containerID
                    )
                }
                for wpid in workerPIDs {
                    group.addTask {
                        await Self.shutdownOne(
                            pid: wpid, port: masterPort,
                            processName: masterName, dockerContainerID: nil
                        )
                    }
                }
                var collected: [PortScanner.KillResult] = []
                for await r in group { collected.append(r) }
                return collected
            }
        }.value

        for pid in allPIDs { killingPIDs.remove(pid) }

        // Single-process / single-container fast path. Docker stops skip the `isAlive` check
        // because the daemon process stays up even after the container stops — the port
        // going away is what confirms success (picked up on the next scan).
        let isDocker = containerID?.isEmpty == false
        var reportedNativeStop = false
        if workerPIDs.isEmpty, let result = results.first {
            let process = result.processName
            let port = "\(result.port)"
            let pid = "\(result.pid)"
            if result.success {
                if !isDocker && PortScanner.isAlive(pid: master.pid) {
                    setKillReport(KillReport(
                        content: .text("report.killUnverified", ["process": process, "port": port, "pid": pid]),
                        isError: true
                    ))
                } else {
                    // Kill verified — now it's safe to commit the snapshot to the history.
                    snapshotStore.save(pendingSnapshot)
                    let content: LocalizedText = isDocker
                        ? .text("report.containerStopped", ["process": process, "port": port])
                        : .text("report.killed", ["process": process, "port": port, "pid": pid])
                    setKillReport(KillReport(content: content, isError: false))
                    reportedNativeStop = !isDocker
                }
            } else {
                let key = isDocker ? "report.containerStopFailed" : "report.killFailed"
                let detail = result.error ?? L10n.text("error.unknown")
                setKillReport(KillReport(
                    content: .text(key, ["process": process, "port": port, "pid": pid, "error": detail]),
                    isError: true
                ))
            }
            await performScan()
            // A killed PID is not proof that the service stopped: launchd/Homebrew-managed
            // daemons (e.g. PostgreSQL with KeepAlive) can be relaunched immediately with
            // a new PID. Never report success while the port is still being listened on.
            if reportedNativeStop, let survivor = await waitForRelaunchedListener(onPort: masterPort) {
                snapshotStore.remove(id: pendingSnapshot.id)
                setKillReport(KillReport(
                    content: .text("report.killRestarted", [
                        "process": masterName,
                        "port": "\(masterPort)",
                        "pid": "\(masterPid)",
                        "newpid": "\(survivor.entry.pid)",
                    ]),
                    isError: true
                ))
            }
            return
        }

        // Fleet kill — aggregate report. Snapshot is saved only if at least one PID
        // (master or worker) was verified dead; otherwise nothing reached the history.
        var successes = 0
        var failures: [LocalizedText] = []
        for r in results {
            if r.success {
                if PortScanner.isAlive(pid: r.pid) {
                    failures.append(.text("report.failure.pidStillAlive", ["pid": "\(r.pid)"]))
                } else {
                    successes += 1
                }
            } else {
                failures.append(.text("report.failure.pidError", [
                    "pid": "\(r.pid)",
                    "error": r.error ?? L10n.text("error.unknown"),
                ]))
            }
        }
        let total = successes + failures.count
        let label: LocalizedText = .text("report.fleetLabel", [
            "process": master.processName,
            "port": "\(master.port)",
            "count": "\(total)",
        ])
        if successes > 0 {
            snapshotStore.save(pendingSnapshot)
        }
        if failures.isEmpty {
            setKillReport(KillReport(content: .key("report.fleetKilled", ["label": label]), isError: false))
        } else {
            let content: LocalizedText = .key("report.fleetPartial", [
                "success": .literal("\(successes)"),
                "total": .literal("\(total)"),
                "label": label,
                "failures": .join(failures),
            ])
            setKillReport(KillReport(content: content, isError: true))
        }

        await performScan()
        // Fleet kills are native (Docker rows never have worker PIDs). Apply the
        // same relaunch verification as the single-process path.
        if successes > 0, let survivor = await waitForRelaunchedListener(onPort: master.port) {
            snapshotStore.remove(id: pendingSnapshot.id)
            setKillReport(KillReport(
                content: .text("report.killRestarted", [
                    "process": master.processName,
                    "port": "\(master.port)",
                    "pid": "\(master.pid)",
                    "newpid": "\(survivor.entry.pid)",
                ]),
                isError: true
            ))
        }
    }

    /// Stop all processes in a project group — snapshots are captured in memory first but
    /// only persisted to the history for rows whose kill was verified (process dead, or
    /// `docker stop` returned 0). Failed or still-alive PIDs produce no snapshot.
    func stopProject(_ group: ProjectGroup) async {
        setKillReport(nil)

        // Deduplicate by (pid, containerID) — a single PID listening on multiple ports
        // only needs one shutdown. A docker-backed row is tracked separately so we route
        // through `docker stop` for each unique container.
        //
        // Snapshots are keyed by a stable *target* identifier (the container id for
        // docker rows, otherwise "pid:<pid>") rather than the raw pid. On macOS, Docker
        // Desktop binds every container's port via the shared `com.docker.backend`
        // daemon — so keying by pid alone would collide across containers and attribute
        // snapshots to the wrong row.
        struct ShutdownTarget {
            let pid: Int32
            let port: UInt16
            let processName: String
            let containerID: String?
            var snapshotKey: String {
                if let cid = containerID, !cid.isEmpty { return "docker:\(cid)" }
                return "pid:\(pid)"
            }
        }
        var targets: [ShutdownTarget] = []
        var pendingSnapshotsByTarget: [String: [LaunchSnapshot]] = [:]
        var seenPIDs = Set<Int32>()
        var seenContainerIDs = Set<String>()
        for display in group.entries {
            let entry = display.entry
            let target: ShutdownTarget
            if let cid = entry.dockerContainerID, !cid.isEmpty {
                target = ShutdownTarget(pid: entry.pid, port: entry.port, processName: entry.processName, containerID: cid)
                // One shutdown per container; but every port belonging to the container
                // still gets its own snapshot so each is independently relaunchable.
                pendingSnapshotsByTarget[target.snapshotKey, default: []].append(entry.toSnapshot())
                guard seenContainerIDs.insert(cid).inserted else { continue }
                targets.append(target)
            } else {
                target = ShutdownTarget(pid: entry.pid, port: entry.port, processName: entry.processName, containerID: nil)
                pendingSnapshotsByTarget[target.snapshotKey, default: []].append(entry.toSnapshot())
                guard seenPIDs.insert(entry.pid).inserted else { continue }
                targets.append(target)
            }
            killingPIDs.insert(entry.pid)
        }

        let results = await withTaskGroup(of: PortScanner.KillResult.self) { taskGroup in
            for target in targets {
                taskGroup.addTask {
                    await Self.shutdownOne(
                        pid: target.pid, port: target.port,
                        processName: target.processName,
                        dockerContainerID: target.containerID
                    )
                }
            }
            var collected: [PortScanner.KillResult] = []
            for await result in taskGroup { collected.append(result) }
            return collected
        }

        for target in targets { killingPIDs.remove(target.pid) }

        var successes = 0
        var failures: [LocalizedText] = []
        for result in results {
            if result.success {
                successes += 1
            } else {
                failures.append(.text("report.failure.portError", [
                    "port": "\(result.port)",
                    "process": result.processName,
                    "error": result.error ?? L10n.text("error.unknown"),
                ]))
            }
        }

        // Final verification for native kills — `docker stop` already blocks until done,
        // so we only re-check PIDs that went through the kill() path. Only now do we commit
        // snapshots for rows whose kill was verified.
        var zombieWarnings: [LocalizedText] = []
        for (target, result) in zip(targets, results) {
            guard result.success else { continue }
            let verified: Bool
            if target.containerID == nil {
                if PortScanner.isAlive(pid: result.pid) {
                    zombieWarnings.append(.text("report.failure.portStillAlive", [
                        "port": "\(result.port)",
                        "process": result.processName,
                        "pid": "\(result.pid)",
                    ]))
                    verified = false
                } else {
                    verified = true
                }
            } else {
                verified = true
            }
            if verified, let snaps = pendingSnapshotsByTarget[target.snapshotKey] {
                for snap in snaps { snapshotStore.save(snap) }
            }
        }

        let total = successes + failures.count
        let project: LocalizedText = .projectName(group.projectName)
        if failures.isEmpty && zombieWarnings.isEmpty {
            let key = successes == 1 ? "report.projectStopped.one" : "report.projectStopped.other"
            setKillReport(KillReport(
                content: .key(key, ["project": project, "count": .literal("\(successes)")]),
                isError: false
            ))
        } else if !failures.isEmpty {
            let content: LocalizedText = .key("report.projectStopPartial", [
                "project": project,
                "success": .literal("\(successes)"),
                "total": .literal("\(total)"),
                "failed": .literal("\(failures.count)"),
                "failures": .join(failures),
            ])
            setKillReport(KillReport(content: content, isError: true))
        } else {
            let content: LocalizedText = .key("report.projectStopUnverified", [
                "project": project,
                "warnings": .join(zombieWarnings),
            ])
            setKillReport(KillReport(content: content, isError: true))
        }

        await performScan()
        if successes > 0, let nativePort = targets.first(where: { $0.containerID == nil })?.port,
           let survivor = await waitForRelaunchedListener(onPort: nativePort) {
            for snap in pendingSnapshotsByTarget.values.flatMap({ $0 }) {
                snapshotStore.remove(id: snap.id)
            }
            setKillReport(KillReport(
                content: .text("report.groupStopRestarted", [
                    "project": L10n.resolve(project),
                    "port": "\(nativePort)",
                    "newpid": "\(survivor.entry.pid)",
                ]),
                isError: true
            ))
        }
    }

    // MARK: - Start (relaunch from snapshot)

    /// Poll up to `budget` for the given port to be bound by a process matching
    /// `projectKey`. Returns `true` as soon as it's observed, `false` on timeout.
    ///
    /// Polling uses the lightweight `PortScanner.isPortListening(_:)` check (skips argv,
    /// cwd, project resolution, CPU time) — previously this ran a full `performScan()`
    /// every 200 ms, costing 200–500 ms per scan on a busy dev box and turning the
    /// verification window into a CPU hog. A full scan runs only once the quick check
    /// succeeds (to confirm the listener matches `projectKey` and refresh the UI), and
    /// once at the end on timeout.
    private func waitForPortReappearance(
        port: UInt16,
        projectKey: String,
        budget: Duration = AppSettings.relaunchVerificationBudget,
        interval: Duration = AppSettings.relaunchPollInterval
    ) async -> Bool {
        let start = ContinuousClock.now
        while ContinuousClock.now - start < budget {
            let isUp = await Task.detached(priority: .userInitiated) {
                PortScanner.isPortListening(port)
            }.value
            if isUp {
                // Confirm the listener is ours (same projectKey) via a full scan.
                await performScan()
                if entries.contains(where: { $0.entry.port == port && $0.entry.projectKey == projectKey }) {
                    return true
                }
                // Port is bound by someone else — keep waiting.
            }
            try? await Task.sleep(for: interval)
        }
        // Final full scan — the port may have come up just past the deadline.
        await performScan()
        return entries.contains { $0.entry.port == port && $0.entry.projectKey == projectKey }
    }

    /// Relaunch a single snapshot. Spawns (or `docker start`s) the process, then polls
    /// up to `relaunchVerificationBudget` for the port to actually become LISTEN before
    /// declaring success. If the port never reappears within the budget we surface an
    /// error — the snapshot stays in the history so the user can retry.
    func startSnapshot(_ snapshot: LaunchSnapshot) async {
        guard !launchingSnapshotIDs.contains(snapshot.id) else { return }
        launchingSnapshotIDs.insert(snapshot.id)
        setKillReport(nil)

        let result = await ProcessLauncher.relaunch(snapshot)

        if !result.success {
            launchingSnapshotIDs.remove(snapshot.id)
            setKillReport(KillReport(
                content: .text("report.launchFailed", [
                    "process": snapshot.processName,
                    "port": "\(snapshot.port)",
                    "error": result.error ?? L10n.text("error.unknown"),
                ]),
                isError: true
            ))
            return
        }

        // Spawn succeeded — now verify the port is actually bound. A successful spawn
        // only means we got a PID back; the process could still fail on startup (missing
        // config, port already taken, DB connection refused, etc.).
        let reappeared = await waitForPortReappearance(
            port: snapshot.port,
            projectKey: snapshot.projectKey
        )
        launchingSnapshotIDs.remove(snapshot.id)

        if reappeared {
            snapshotStore.remove(id: snapshot.id)
            setKillReport(KillReport(
                content: .text("report.launched", [
                    "process": snapshot.processName,
                    "port": "\(snapshot.port)",
                ]),
                isError: false
            ))
        } else {
            let seconds = Int(AppSettings.relaunchVerificationBudget.components.seconds)
            setKillReport(KillReport(
                content: .text("report.launchTimedOut", [
                    "process": snapshot.processName,
                    "port": "\(snapshot.port)",
                    "seconds": "\(seconds)",
                ]),
                isError: true
            ))
        }
    }

    /// Relaunch every snapshot for a project, sequentially by role (DB → Cache → Back →
    /// MCP → Front → Other) so that downstream services see their dependencies already
    /// bound. Processes within the same role bucket run in parallel.
    func startProject(projectKey: String) async {
        let allSnapshots = snapshotStore.all(for: projectKey)
        guard !allSnapshots.isEmpty else { return }
        setKillReport(nil)
        let projectName = allSnapshots.first?.projectName ?? projectKey
        let project: LocalizedText = .projectName(projectName)

        let buckets = Dictionary(grouping: allSnapshots) { RelaunchRole.from(roleLabel: $0.roleLabel) }
        let sortedRoles = buckets.keys.sorted { $0.rawValue < $1.rawValue }

        var successes = 0
        var failures: [LocalizedText] = []

        // Mark every snapshot as "launching" up front — the per-row spinner must stay
        // lit during both the spawn and the port-bind verification. IDs are cleared
        // one-by-one below as each port comes up (or after the budget expires).
        for snap in allSnapshots { launchingSnapshotIDs.insert(snap.id) }

        for (index, role) in sortedRoles.enumerated() {
            guard let bucket = buckets[role], !bucket.isEmpty else { continue }

            let results = await withTaskGroup(of: (LaunchSnapshot, ProcessLauncher.LaunchResult).self) { taskGroup in
                for snap in bucket {
                    taskGroup.addTask { (snap, await ProcessLauncher.relaunch(snap)) }
                }
                var out: [(LaunchSnapshot, ProcessLauncher.LaunchResult)] = []
                for await r in taskGroup { out.append(r) }
                return out
            }

            for (snap, r) in results {
                if r.success {
                    successes += 1
                } else {
                    // Spawn itself failed — stop showing the spinner for this row now.
                    launchingSnapshotIDs.remove(snap.id)
                    failures.append(.text("report.failure.portError", [
                        "port": "\(snap.port)",
                        "process": snap.processName,
                        "error": r.error ?? L10n.text("error.unknown"),
                    ]))
                }
            }

            // Only pause between role buckets, not after the last one.
            if index < sortedRoles.count - 1 {
                try? await Task.sleep(for: .milliseconds(500))
            }
        }

        // Verify each spawn actually bound its port. One rescan loop shared across all
        // snapshots in this project. Snapshots whose ports come up get removed from the
        // history; the rest are kept (failed launches or slow starters). Spinner stays
        // lit per row until the port is verified up or the budget expires.
        //
        // Each iteration uses the lightweight `PortScanner.isPortListening(_:)` check
        // per pending port (skips argv/cwd/project enrichment) and only pays for a full
        // `performScan()` when at least one port has come up — this is what confirms
        // the listener belongs to the expected `projectKey` and updates the UI.
        let start = ContinuousClock.now
        var pendingPorts = Set(allSnapshots.map { $0.port })
        while !pendingPorts.isEmpty && ContinuousClock.now - start < AppSettings.relaunchVerificationBudget {
            let portsToCheck = pendingPorts
            let listeningPorts: Set<UInt16> = await Task.detached(priority: .userInitiated) {
                Set(portsToCheck.filter { PortScanner.isPortListening($0) })
            }.value
            if !listeningPorts.isEmpty {
                await performScan()
                let runningNow = Set(entries.filter { $0.entry.projectKey == projectKey }.map { $0.entry.port })
                let justCameUp = pendingPorts.intersection(runningNow)
                if !justCameUp.isEmpty {
                    for snap in allSnapshots where justCameUp.contains(snap.port) {
                        snapshotStore.remove(id: snap.id)
                        launchingSnapshotIDs.remove(snap.id)
                    }
                    pendingPorts.subtract(justCameUp)
                }
            }
            if pendingPorts.isEmpty { break }
            try? await Task.sleep(for: AppSettings.relaunchPollInterval)
        }

        // Clear any remaining spinners — the budget expired without these ports coming up.
        for snap in allSnapshots where pendingPorts.contains(snap.port) {
            launchingSnapshotIDs.remove(snap.id)
        }

        let verified = allSnapshots.count - pendingPorts.count
        let total = successes + failures.count
        if failures.isEmpty && pendingPorts.isEmpty {
            let key = verified == 1 ? "report.projectLaunched.one" : "report.projectLaunched.other"
            setKillReport(KillReport(
                content: .key(key, ["project": project, "count": .literal("\(verified)")]),
                isError: false
            ))
        } else if failures.isEmpty {
            let budget = Int(AppSettings.relaunchVerificationBudget.components.seconds)
            let missing = pendingPorts.sorted().map(String.init).joined(separator: ", ")
            setKillReport(KillReport(
                content: .key("report.projectLaunchTimedOut", [
                    "project": project,
                    "total": .literal("\(total)"),
                    "missing": .literal(missing),
                    "budget": .literal("\(budget)"),
                ]),
                isError: true
            ))
        } else {
            let content: LocalizedText = .key("report.projectLaunchPartial", [
                "project": project,
                "success": .literal("\(successes)"),
                "total": .literal("\(total)"),
                "failed": .literal("\(failures.count)"),
                "failures": .join(failures),
            ])
            setKillReport(KillReport(content: content, isError: true))
        }
    }
}
