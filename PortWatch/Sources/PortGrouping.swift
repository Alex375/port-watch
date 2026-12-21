import Foundation

/// How the popover arranges running ports.
enum PortListDisplayMode: String, CaseIterable, Identifiable, Sendable {
    /// Group by who opened the port: apps, projects, containers, Homebrew, system, other.
    case byApp = "app"
    /// Compatibility view: group by the detected role (Front / Back / DB / …).
    case byType = "type"

    var id: String { rawValue }
}

enum PortSourceKind: String, Sendable {
    case app
    case project
    case docker
    case homebrew
    case system
    case other
    case custom
}

/// The real origin of a listener. One port has exactly one automatic source.
struct PortSource: Hashable, Sendable {
    let kind: PortSourceKind
    let name: String
    let id: String
    /// Stable location of a user app bundle when `kind == .app`.
    var bundlePath: String? = nil
}

enum PortGroupKind: String, Sendable {
    case app
    case project
    case docker
    case homebrew
    case system
    case other
    case role
    case unclassified
    case custom
}

/// Ordering of list sections in the popover.
enum PortGroupSortMode: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case nameAscending
    case nameDescending
    case countDescending

    var id: String { rawValue }
}

/// A user-created list shown in the source view. Persisted by its stable UUID;
/// its title can be changed or the list deleted without touching service rules.
struct PortCustomList: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var title: String
}

/// One selectable destination in the per-row membership menu.
struct PortMembershipOption: Identifiable, Sendable {
    let id: String
    let title: String
    let isMember: Bool
}

/// Pure grouping rules shared by the UI and unit tests.
///
/// A listener has one automatic source, but may be shown in several lists: the manual
/// memberships stored per service override the automatic list and may name multiple
/// destinations (for example a system PostgreSQL shared by several projects).
enum PortGrouping {
    static let homebrewID = "homebrew"
    static let systemID = "system"
    static let otherID = "other"
    static let roleUnclassified = "__unclassified"

    // MARK: Source detection

    /// Enclosing `.app` bundle name and absolute path. A framework helper nested
    /// inside an app resolves to its host app bundle, not to the nested helper.
    nonisolated static func appBundleInfo(forPath path: String) -> (name: String, path: String)? {
        guard !path.isEmpty else { return nil }
        let components = URL(fileURLWithPath: path).pathComponents
        guard components.first == "/",
              let index = components.firstIndex(where: { $0.hasSuffix(".app") }), index > 0 else { return nil }
        let bundlePath = "/" + components[1...index].joined(separator: "/")
        let name = String(components[index].dropLast(4))
        return name.isEmpty ? nil : (name, bundlePath)
    }

    nonisolated static func appBundleName(forPath path: String) -> String? {
        appBundleInfo(forPath: path)?.name
    }

    /// Manual role labels that can be assigned in the role view.
    nonisolated static let assignableRoles = ["Front", "Back", "DB", "Cache", "MCP", "Claude"]

    nonisolated static func source(for entry: PortEntry) -> PortSource {
        // 1. Containers keep their Docker identity.
        if let containerID = entry.dockerContainerID, !containerID.isEmpty {
            let name = entry.projectName.hasPrefix("Docker: ")
                ? String(entry.projectName.dropFirst("Docker: ".count))
                : entry.projectName
            return PortSource(kind: .docker, name: name, id: "docker:\(containerID)")
        }

        let path = entry.processPath
        let lowerPath = path.lowercased()

        // 2. Desktop apps: the enclosing .app bundle wins over an installation path.
        //    A process spawned by an app (e.g. cloudflared started by DeepSeek Harness)
        //    also belongs to that app, even when its cwd looks like an ordinary folder.
        //    Runtime interpreters are the exception: Homebrew Python's executable sits
        //    inside `Python.framework/.../Python.app`, which is a runtime bundle, not a
        //    desktop app. It must fall through to project detection so `python3 -m
        //    http.server` in a project is grouped under that project.
        let directBundlePath = appBundleInfo(forPath: path)?.path
        let isRuntimeBundle = lowerPath.contains("/.framework/")
            || lowerPath.contains("/cellar/")
            || lowerPath.hasPrefix("/opt/homebrew/")
            || lowerPath.hasPrefix("/usr/local/opt/")
        let bundlePath = entry.owningAppBundlePath ?? (isRuntimeBundle ? nil : directBundlePath)
        if let bundlePath {
            let lowerBundle = bundlePath.lowercased()
            if lowerPath.hasPrefix("/system/") || lowerPath.hasPrefix("/library/apple/")
                || lowerBundle.hasPrefix("/system/") || lowerBundle.hasPrefix("/library/apple/") {
                return PortSource(kind: .system, name: "System", id: systemID)
            }
            let appName = appBundleInfo(forPath: bundlePath)?.name ?? URL(fileURLWithPath: bundlePath).deletingPathExtension().lastPathComponent
            // Path, not the display name: two same-named bundles in different locations
            // are distinct apps with distinct icons and manual rules.
            return PortSource(kind: .app, name: appName, id: "app:\(bundlePath)", bundlePath: bundlePath)
        }

        // 3. Development projects (git root or project manifest found from cwd).
        //    Checked before the executable path so a project run by Homebrew's node
        //    still belongs to the project, not to Homebrew.
        if entry.projectKey.hasPrefix("/") {
            return PortSource(kind: .project, name: entry.projectName, id: "project:\(entry.projectKey)")
        }

        // 4. Homebrew-installed services and runtimes.
        let homebrewPrefixes = ["/opt/homebrew/", "/usr/local/cellar/", "/usr/local/opt/", "/home/linuxbrew/", "/usr/local/bin/", "/usr/local/sbin/"]
        if homebrewPrefixes.contains(where: { lowerPath.hasPrefix($0) }) {
            return PortSource(kind: .homebrew, name: "Homebrew", id: homebrewID)
        }

        // 5. Apple / Unix system components.
        let systemPrefixes = ["/system/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/usr/bin/", "/library/apple/", "/usr/lib/"]
        if systemPrefixes.contains(where: { lowerPath.hasPrefix($0) }) {
            return PortSource(kind: .system, name: "System", id: systemID)
        }

        // 6. A known service port that did not come from a project or Homebrew.
        if entry.projectKey.hasPrefix("known:") {
            return PortSource(kind: .system, name: entry.projectName, id: systemID)
        }

        // Projects identified by callers that only provide a name (tests, plugins).
        if entry.projectName != "Other", !entry.projectName.isEmpty {
            return PortSource(kind: .project, name: entry.projectName, id: "project:\(entry.projectKey)")
        }

        // 7. Anything else is shown together as Other, never mixed into a project.
        return PortSource(kind: .other, name: "Other", id: otherID)
    }

    /// Identity of a service for manual rules. Deliberately not the PID: the same
    /// service keeps its membership across restarts, while a different program on
    /// the same port has a different key and never inherits the old attribution.
    nonisolated static func serviceKey(for entry: PortEntry) -> String {
        let auto = source(for: entry)
        let executable = URL(fileURLWithPath: entry.processPath).lastPathComponent.lowercased()
        return "\(auto.id)|\(entry.processName.lowercased())|\(executable)|\(entry.port)"
    }

    // MARK: Group building

    nonisolated static func groups(
        for displays: [PortEntryDisplay],
        mode: PortListDisplayMode,
        manualMemberships: [String: [String]],
        customLists: [PortCustomList] = [],
        sortMode: PortGroupSortMode = .automatic
    ) -> [ProjectGroup] {
        let base: [ProjectGroup]
        switch mode {
        case .byType:
            base = roleGroups(displays)
        case .byApp:
            base = sourceGroups(displays, manualMemberships: manualMemberships, customLists: customLists)
        }
        return sorted(base, by: sortMode)
    }

    /// Display title in the user's current language; used as the visible sort key.
    private nonisolated static func displayTitle(for group: ProjectGroup) -> String {
        switch group.kind {
        case .role: return L10n.roleName(group.projectName)
        case .unclassified: return L10n.text("grouping.unclassified")
        case .homebrew: return L10n.text("grouping.source.homebrew")
        case .system: return L10n.text("grouping.source.system")
        case .other: return L10n.projectName("Other")
        default: return group.projectName
        }
    }

    private nonisolated static func sorted(_ groups: [ProjectGroup], by mode: PortGroupSortMode) -> [ProjectGroup] {
        switch mode {
        case .automatic:
            return groups
        case .nameAscending:
            return groups.enumerated().sorted { lhs, rhs in
                let result = displayTitle(for: lhs.element).localizedCaseInsensitiveCompare(displayTitle(for: rhs.element))
                return result == .orderedSame ? lhs.offset < rhs.offset : result == .orderedAscending
            }.map(\.element)
        case .nameDescending:
            return groups.enumerated().sorted { lhs, rhs in
                let result = displayTitle(for: lhs.element).localizedCaseInsensitiveCompare(displayTitle(for: rhs.element))
                return result == .orderedSame ? lhs.offset < rhs.offset : result == .orderedDescending
            }.map(\.element)
        case .countDescending:
            return groups.enumerated().sorted { lhs, rhs in
                if lhs.element.entries.count != rhs.element.entries.count {
                    return lhs.element.entries.count > rhs.element.entries.count
                }
                return lhs.offset < rhs.offset
            }.map(\.element)
        }
    }

    private nonisolated static func roleGroups(_ displays: [PortEntryDisplay]) -> [ProjectGroup] {
        let order = ["Front", "Back", "DB", "Cache", "MCP", "Claude"]
        var buckets: [String: [PortEntryDisplay]] = [:]
        for display in displays {
            let role = display.effectiveRoleLabel ?? roleUnclassified
            buckets[role, default: []].append(display)
        }
        return buckets.map { role, entries in
            ProjectGroup(
                projectName: role == roleUnclassified ? "Other" : role,
                entries: entries,
                kind: role == roleUnclassified ? .unclassified : .role,
                groupID: "role:\(role)"
            )
        }
        .sorted { lhs, rhs in
            let l = order.firstIndex(of: lhs.projectName) ?? order.count
            let r = order.firstIndex(of: rhs.projectName) ?? order.count
            if l != r { return l < r }
            return lhs.projectName < rhs.projectName
        }
    }

    nonisolated static func sourceGroups(
        _ displays: [PortEntryDisplay],
        manualMemberships: [String: [String]],
        customLists: [PortCustomList] = []
    ) -> [ProjectGroup] {
        let customByID = Dictionary(customLists.map { ("custom:\($0.id)", $0.title) }, uniquingKeysWith: { first, _ in first })
        var autoByID: [String: PortSource] = [:]
        for display in displays {
            let source = source(for: display.entry)
            autoByID[source.id] = source
        }
        var bucketEntries: [String: [PortEntryDisplay]] = [:]
        var bucketSources: [String: PortSource] = [:]

        for display in displays {
            let auto = source(for: display.entry)
            let manual = manualMemberships[serviceKey(for: display.entry)]
            let memberships = (manual?.isEmpty == false ? manual! : [auto.id])
            for groupID in memberships {
                if bucketEntries[groupID] == nil {
                    if let title = customByID[groupID] {
                        bucketSources[groupID] = PortSource(kind: .custom, name: title, id: groupID)
                    } else {
                        bucketSources[groupID] = autoByID[groupID] ?? descriptor(forGroupID: groupID)
                    }
                }
                if bucketEntries[groupID]?.contains(where: { $0.id == display.id }) != true {
                    bucketEntries[groupID, default: []].append(display)
                }
            }
        }

        // Lists only exist in the foreground while at least one running service belongs
        // to them. Manual rules and empty custom lists stay in preferences, so they
        // reappear automatically when the associated service starts again.
        return bucketEntries.map { groupID, entries in
            let descriptor = bucketSources[groupID] ?? descriptor(forGroupID: groupID, customLists: customLists)
            return ProjectGroup(
                projectName: displayTitle(for: descriptor),
                entries: entries,
                kind: groupKind(for: descriptor.kind),
                bundlePath: descriptor.bundlePath,
                customListID: descriptor.kind == .custom ? String(groupID.dropFirst("custom:".count)) : nil,
                groupID: groupID
            )
        }
        .sorted(by: groupSort)
    }

    private nonisolated static func groupKind(for sourceKind: PortSourceKind) -> PortGroupKind {
        switch sourceKind {
        case .app: return .app
        case .project: return .project
        case .docker: return .docker
        case .homebrew: return .homebrew
        case .system: return .system
        case .other: return .other
        case .custom: return .custom
        }
    }

    /// Canonical display name stored in `ProjectGroup.projectName`.
    /// Localizable kinds use a stable English token that the UI translates.
    private nonisolated static func displayTitle(for descriptor: PortSource) -> String {
        switch descriptor.kind {
        case .project:
            if !descriptor.name.isEmpty { return descriptor.name }
            let path = String(descriptor.id.dropFirst("project:".count))
            return URL(fileURLWithPath: path).lastPathComponent
        case .app:
            return descriptor.name
        case .docker:
            return descriptor.name
        case .homebrew, .system, .other, .custom:
            return descriptor.name
        }
    }

    /// Rebuilds a source descriptor from a stored group ID. This keeps manual
    /// memberships meaningful even when the target project is not running.
    nonisolated static func descriptor(forGroupID id: String, customLists: [PortCustomList] = []) -> PortSource {
        if id.hasPrefix("custom:") {
            let uuid = String(id.dropFirst("custom:".count))
            let title = customLists.first(where: { $0.id == uuid })?.title ?? uuid
            return PortSource(kind: .custom, name: title, id: id)
        }
        if id == homebrewID { return PortSource(kind: .homebrew, name: "Homebrew", id: id) }
        if id == systemID { return PortSource(kind: .system, name: "System", id: id) }
        if id == otherID { return PortSource(kind: .other, name: "Other", id: id) }
        if id.hasPrefix("app:/") {
            let path = String(id.dropFirst(4))
            let name = appBundleInfo(forPath: path)?.name ?? URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
            return PortSource(kind: .app, name: name, id: id, bundlePath: path)
        }
        if id.hasPrefix("app:") {
            // Legacy rules stored `app:<display name>`; still resolvable by name.
            let name = String(id.dropFirst(4))
            return PortSource(kind: .app, name: name, id: id)
        }
        if id.hasPrefix("project:") {
            let path = String(id.dropFirst("project:".count))
            let name = path.hasPrefix("/") ? URL(fileURLWithPath: path).lastPathComponent : path
            return PortSource(kind: .project, name: name, id: id)
        }
        if id.hasPrefix("docker:") {
            let cid = String(id.dropFirst("docker:".count))
            return PortSource(kind: .docker, name: "Docker: \(cid)", id: id)
        }
        return PortSource(kind: .other, name: "Other", id: otherID)
    }

    private nonisolated static func groupSort(_ lhs: ProjectGroup, _ rhs: ProjectGroup) -> Bool {
        let rank: [PortGroupKind: Int] = [.project: 0, .app: 1, .docker: 2, .homebrew: 3, .system: 4, .custom: 5, .other: 6]
        let l = rank[lhs.kind] ?? 9
        let r = rank[rhs.kind] ?? 9
        if l != r { return l < r }
        return lhs.projectName.localizedCaseInsensitiveCompare(rhs.projectName) == .orderedAscending
    }

    // MARK: Manual memberships

    /// A service is shared when manual rules place it in more than one list.
    nonisolated static func isShared(_ entry: PortEntry, manualMemberships: [String: [String]]) -> Bool {
        guard let groups = manualMemberships[serviceKey(for: entry)] else { return false }
        return Set(groups).count > 1
    }

    /// Destinations offered by the row's membership menu: every current source
    /// plus any target already stored in a manual rule.
    nonisolated static func membershipOptions(
        for display: PortEntryDisplay,
        among displays: [PortEntryDisplay],
        manualMemberships: [String: [String]],
        customLists: [PortCustomList] = []
    ) -> [PortMembershipOption] {
        let auto = source(for: display.entry).id
        let selected = Set(manualMemberships[serviceKey(for: display.entry)] ?? [auto])
        var descriptors: [String: PortSource] = [:]
        for item in displays {
            let source = source(for: item.entry)
            descriptors[source.id] = source
        }
        for list in customLists {
            let id = "custom:\(list.id)"
            descriptors[id] = PortSource(kind: .custom, name: list.title, id: id)
        }
        for groups in manualMemberships.values {
            for id in groups where descriptors[id] == nil {
                descriptors[id] = descriptor(forGroupID: id, customLists: customLists)
            }
        }
        return descriptors.values
            .map { PortMembershipOption(id: $0.id, title: displayTitle(for: $0), isMember: selected.contains($0.id)) }
            .sorted { lhs, rhs in
                let lk = descriptor(forGroupID: lhs.id, customLists: customLists).kind
                let rk = descriptor(forGroupID: rhs.id, customLists: customLists).kind
                let rank: [PortSourceKind: Int] = [.project: 0, .app: 1, .docker: 2, .homebrew: 3, .system: 4, .custom: 5, .other: 6]
                let l = rank[lk] ?? 9
                let r = rank[rk] ?? 9
                if l != r { return l < r }
                return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
            }
    }

    /// Adds or removes one destination. The first manual edit starts from the
    /// automatic source, so toggling one extra project keeps the real source too.
    nonisolated static func togglingMembership(
        groupID: String,
        for display: PortEntryDisplay,
        manualMemberships: [String: [String]]
    ) -> [String: [String]] {
        var updated = manualMemberships
        let key = serviceKey(for: display.entry)
        let auto = source(for: display.entry).id
        var current = updated[key] ?? [auto]
        if let index = current.firstIndex(of: groupID) {
            current.remove(at: index)
        } else {
            current.append(groupID)
        }
        if current.isEmpty || current == [auto] {
            updated.removeValue(forKey: key)
        } else {
            updated[key] = current
        }
        return updated
    }

    /// Removes a deleted custom list from every service rule. A service that
    /// only pointed at that list falls back to automatic attribution.
    nonisolated static func deletingCustomList(
        id: String,
        manualMemberships: [String: [String]]
    ) -> [String: [String]] {
        let target = "custom:\(id)"
        var updated: [String: [String]] = [:]
        for (service, groups) in manualMemberships {
            let remaining = groups.filter { $0 != target }
            if !remaining.isEmpty { updated[service] = remaining }
        }
        return updated
    }

    /// Drops manual rules for one service, returning it to automatic attribution.
    nonisolated static func resettingMembership(
        for display: PortEntryDisplay,
        manualMemberships: [String: [String]]
    ) -> [String: [String]] {
        var updated = manualMemberships
        updated.removeValue(forKey: serviceKey(for: display.entry))
        return updated
    }
}
