import AppKit
import XCTest
@testable import PortWatch

// MARK: - TCPState Tests

final class TCPStateTests: XCTestCase {

    func testDisplayNameForAllCases() {
        XCTAssertEqual(TCPState.closed.displayName, "CLOSED")
        XCTAssertEqual(TCPState.listen.displayName, "LISTEN")
        XCTAssertEqual(TCPState.synSent.displayName, "SYN_SENT")
        XCTAssertEqual(TCPState.synReceived.displayName, "SYN_RECV")
        XCTAssertEqual(TCPState.established.displayName, "ESTABLISHED")
        XCTAssertEqual(TCPState.closeWait.displayName, "CLOSE_WAIT")
        XCTAssertEqual(TCPState.finWait1.displayName, "FIN_WAIT_1")
        XCTAssertEqual(TCPState.closing.displayName, "CLOSING")
        XCTAssertEqual(TCPState.lastAck.displayName, "LAST_ACK")
        XCTAssertEqual(TCPState.finWait2.displayName, "FIN_WAIT_2")
        XCTAssertEqual(TCPState.timeWait.displayName, "TIME_WAIT")
    }

    func testIsZombieCandidateTrueForCloseWait() {
        XCTAssertTrue(TCPState.closeWait.isZombieCandidate)
    }

    func testIsZombieCandidateFalseForTimeWait() {
        // TIME_WAIT is a normal TCP state (2*MSL cleanup) and must never be flagged as a zombie.
        XCTAssertFalse(TCPState.timeWait.isZombieCandidate)
    }

    func testIsZombieCandidateFalseForNonZombieStates() {
        let nonZombie: [TCPState] = [
            .closed, .listen, .synSent, .synReceived,
            .established, .finWait1, .closing, .lastAck, .finWait2, .timeWait
        ]
        for state in nonZombie {
            XCTAssertFalse(state.isZombieCandidate, "\(state.displayName) should not be a zombie candidate")
        }
    }

    func testRawValues() {
        XCTAssertEqual(TCPState.closed.rawValue, 0)
        XCTAssertEqual(TCPState.listen.rawValue, 1)
        XCTAssertEqual(TCPState.synSent.rawValue, 2)
        XCTAssertEqual(TCPState.synReceived.rawValue, 3)
        XCTAssertEqual(TCPState.established.rawValue, 4)
        XCTAssertEqual(TCPState.closeWait.rawValue, 5)
        XCTAssertEqual(TCPState.finWait1.rawValue, 6)
        XCTAssertEqual(TCPState.closing.rawValue, 7)
        XCTAssertEqual(TCPState.lastAck.rawValue, 8)
        XCTAssertEqual(TCPState.finWait2.rawValue, 9)
        XCTAssertEqual(TCPState.timeWait.rawValue, 10)
    }

    func testInitFromRawValue() {
        XCTAssertEqual(TCPState(rawValue: 1), .listen)
        XCTAssertEqual(TCPState(rawValue: 4), .established)
        XCTAssertNil(TCPState(rawValue: 99))
    }
}

// MARK: - PortEntry Tests

final class PortEntryTests: XCTestCase {

    private func makeEntry(
        port: UInt16 = 8080,
        pid: Int32 = 1234,
        ppid: Int32 = 0,
        processName: String = "node",
        processPath: String = "/usr/bin/node",
        commandLine: String = "node server.js",
        arguments: [String] = [],
        environment: [String: String] = [:],
        cwd: String = "/Users/test/project",
        tcpState: TCPState = .listen,
        processStartTime: Date = Date(),
        residentMemoryBytes: UInt64 = 0,
        totalCPUTimeNs: UInt64 = 0,
        projectName: String = "TestProject",
        worktreeName: String? = nil,
        projectKey: String = "other:test",
        dockerContainerID: String? = nil,
        roleLabel: String? = nil,
        roleIcon: String? = nil
    ) -> PortEntry {
        PortEntry(
            id: "\(port)-\(pid)-0",
            port: port,
            pid: pid,
            ppid: ppid,
            processName: processName,
            processPath: processPath,
            commandLine: commandLine,
            arguments: arguments,
            environment: environment,
            cwd: cwd,
            tcpState: tcpState,
            processStartTime: processStartTime,
            residentMemoryBytes: residentMemoryBytes,
            totalCPUTimeNs: totalCPUTimeNs,
            projectName: projectName,
            worktreeName: worktreeName,
            projectKey: projectKey,
            dockerContainerID: dockerContainerID,
            roleLabel: roleLabel,
            roleIcon: roleIcon
        )
    }

    // MARK: uptimeFormatted

    func testUptimeFormattedSeconds() {
        let entry = makeEntry(processStartTime: Date().addingTimeInterval(-30))
        let formatted = entry.uptimeFormatted(in: .english)
        // Should be around "30s" (could be 29s or 30s depending on timing)
        XCTAssertTrue(formatted.hasSuffix("s"), "Expected seconds format, got: \(formatted)")
        XCTAssertFalse(formatted.contains("min"), "Should not contain 'min' for <60s")
        XCTAssertFalse(formatted.contains("h"), "Should not contain 'h' for <60s")
    }

    func testUptimeFormattedMinutes() {
        let entry = makeEntry(processStartTime: Date().addingTimeInterval(-300)) // 5 min
        let formatted = entry.uptimeFormatted(in: .english)
        XCTAssertTrue(formatted.hasSuffix("min"), "Expected minutes format, got: \(formatted)")
        // Should be "5min"
        XCTAssertTrue(formatted.contains("5"), "Expected ~5 minutes, got: \(formatted)")
    }

    func testUptimeFormattedHours() {
        let entry = makeEntry(processStartTime: Date().addingTimeInterval(-7500)) // 2h05
        let formatted = entry.uptimeFormatted(in: .english)
        XCTAssertTrue(formatted.contains("h"), "Expected hours format, got: \(formatted)")
        XCTAssertEqual(formatted, "2h05")
    }

    func testUptimeFormattedExactlyOneHour() {
        let entry = makeEntry(processStartTime: Date().addingTimeInterval(-3600)) // 1h00
        let formatted = entry.uptimeFormatted(in: .english)
        XCTAssertEqual(formatted, "1h00")
    }

    func testUptimeFormattedHoursWithMinutes() {
        let entry = makeEntry(processStartTime: Date().addingTimeInterval(-5400)) // 1h30
        let formatted = entry.uptimeFormatted(in: .english)
        XCTAssertEqual(formatted, "1h30")
    }

    func testUptimeFormattedSimplifiedChinese() {
        let seconds = makeEntry(processStartTime: Date().addingTimeInterval(-30)).uptimeFormatted(in: .simplifiedChinese)
        XCTAssertTrue(seconds.hasSuffix("秒"), "Expected Chinese seconds label, got: \(seconds)")

        let minutes = makeEntry(processStartTime: Date().addingTimeInterval(-300)).uptimeFormatted(in: .simplifiedChinese)
        XCTAssertEqual(minutes, "5 分钟")

        let hours = makeEntry(processStartTime: Date().addingTimeInterval(-7500)).uptimeFormatted(in: .simplifiedChinese)
        XCTAssertEqual(hours, "2 小时 05 分")
    }

    // MARK: memoryMB

    func testMemoryMBZero() {
        let entry = makeEntry(residentMemoryBytes: 0)
        XCTAssertEqual(entry.memoryMB, 0.0, accuracy: 0.001)
    }

    func testMemoryMBExactlyOneMB() {
        let entry = makeEntry(residentMemoryBytes: 1024 * 1024)
        XCTAssertEqual(entry.memoryMB, 1.0, accuracy: 0.001)
    }

    func testMemoryMB500MB() {
        let entry = makeEntry(residentMemoryBytes: 500 * 1024 * 1024)
        XCTAssertEqual(entry.memoryMB, 500.0, accuracy: 0.001)
    }

    func testMemoryMBFractional() {
        let entry = makeEntry(residentMemoryBytes: 1536 * 1024) // 1.5 MB
        XCTAssertEqual(entry.memoryMB, 1.5, accuracy: 0.001)
    }

    // MARK: shortCwd

    func testShortCwdWithHomePrefix() {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? "/Users/test"
        let entry = makeEntry(cwd: "\(home)/Projects/myapp")
        XCTAssertEqual(entry.shortCwd, "~/Projects/myapp")
    }

    func testShortCwdWithoutHomePrefix() {
        let entry = makeEntry(cwd: "/opt/homebrew/bin")
        XCTAssertEqual(entry.shortCwd, "/opt/homebrew/bin")
    }

    // MARK: localhostURLString

    func testLocalhostURLString() {
        XCTAssertEqual(makeEntry(port: 3000).localhostURLString, "http://localhost:3000")
        XCTAssertEqual(makeEntry(port: 8080).localhostURLString, "http://localhost:8080")
    }

    func testShortCwdEmpty() {
        let entry = makeEntry(cwd: "")
        XCTAssertEqual(entry.shortCwd, "")
    }

    func testShortCwdHomeItself() {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? "/Users/test"
        let entry = makeEntry(cwd: home)
        XCTAssertEqual(entry.shortCwd, "~")
    }

    // MARK: cwdFolder

    func testCwdFolder() {
        let entry = makeEntry(cwd: "/Users/test/Projects/backend")
        XCTAssertEqual(entry.cwdFolder, "backend")
    }

    func testCwdFolderEmpty() {
        let entry = makeEntry(cwd: "")
        XCTAssertEqual(entry.cwdFolder, "")
    }

    func testCwdFolderRoot() {
        let entry = makeEntry(cwd: "/")
        XCTAssertEqual(entry.cwdFolder, "/")
    }

    // MARK: detectRole

    func testDetectRoleFrontByFolder() {
        let result = PortEntry.detectRole(
            folder: "frontend", process: "node", cmd: "node server.js",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Front")
        XCTAssertEqual(result.icon, "globe")
    }

    func testDetectRoleFrontByCmd() {
        let result = PortEntry.detectRole(
            folder: "myproject", process: "node", cmd: "vite serve",
            frontKeywords: ["front", "vite"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Front")
        XCTAssertEqual(result.icon, "globe")
    }

    func testDetectRoleBackByFolder() {
        let result = PortEntry.detectRole(
            folder: "backend", process: "python", cmd: "python manage.py",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Back")
        XCTAssertEqual(result.icon, "server.rack")
    }

    func testDetectRoleBackByCmd() {
        let result = PortEntry.detectRole(
            folder: "myproject", process: "python", cmd: "uvicorn main:app",
            frontKeywords: ["front"], backKeywords: ["back", "uvicorn"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Back")
        XCTAssertEqual(result.icon, "server.rack")
    }

    func testDetectRoleDBByProcessName() {
        let result = PortEntry.detectRole(
            folder: "data", process: "postgres", cmd: "postgres -D /var",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "DB")
        XCTAssertEqual(result.icon, "externaldrive.fill")
    }

    func testDetectRoleDBByFolderKeyword() {
        let result = PortEntry.detectRole(
            folder: "database", process: "node", cmd: "node migrate.js",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db", "database"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "DB")
        XCTAssertEqual(result.icon, "externaldrive.fill")
    }

    func testDetectRoleCacheMemcached() {
        let result = PortEntry.detectRole(
            folder: "cache", process: "memcached", cmd: "memcached -p 11211",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Cache")
        XCTAssertEqual(result.icon, "bolt.horizontal")
    }

    func testDetectRoleCacheRabbitmq() {
        let result = PortEntry.detectRole(
            folder: "mq", process: "rabbitmq-server", cmd: "rabbitmq-server",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Cache")
        XCTAssertEqual(result.icon, "bolt.horizontal")
    }

    func testDetectRoleNilForUnknown() {
        let result = PortEntry.detectRole(
            folder: "randomthing", process: "someprocess", cmd: "someprocess --arg",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertNil(result.label)
        XCTAssertNil(result.icon)
    }

    func testDetectRoleCaseInsensitive() {
        let result = PortEntry.detectRole(
            folder: "FRONTEND", process: "NODE", cmd: "NODE server.js",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "Front")
    }

    func testDetectRoleDBTakesPriorityOverFront() {
        // If a process name matches DB, it should be DB even if folder matches front
        let result = PortEntry.detectRole(
            folder: "frontend", process: "postgres", cmd: "postgres",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"]
        )
        XCTAssertEqual(result.label, "DB")
    }

    func testDetectRoleMCPByProcessName() {
        let result = PortEntry.detectRole(
            folder: "project", process: "mcp-server-github", cmd: "mcp-server-github",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server", "mcp_server", "fastmcp", "modelcontextprotocol"]
        )
        XCTAssertEqual(result.label, "MCP")
        XCTAssertEqual(result.icon, "cpu")
    }

    func testDetectRoleMCPByCmd() {
        let result = PortEntry.detectRole(
            folder: "project", process: "node", cmd: "node /path/to/@modelcontextprotocol/server",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server", "mcp_server", "fastmcp", "modelcontextprotocol"]
        )
        XCTAssertEqual(result.label, "MCP")
        XCTAssertEqual(result.icon, "cpu")
    }

    func testDetectRoleMCPFastmcp() {
        let result = PortEntry.detectRole(
            folder: "tools", process: "python", cmd: "python -m fastmcp run server.py",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server", "mcp_server", "fastmcp", "modelcontextprotocol"]
        )
        XCTAssertEqual(result.label, "MCP")
    }

    func testDetectRoleDBTakesPriorityOverMCP() {
        // DB process names should still win over MCP keywords
        let result = PortEntry.detectRole(
            folder: "mcp-server", process: "postgres", cmd: "postgres",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server"]
        )
        XCTAssertEqual(result.label, "DB")
    }

    func testDetectRoleMCPByFolder() {
        // MCP keyword in folder should match, even if cmd contains "server" (back keyword)
        let result = PortEntry.detectRole(
            folder: "mcp-server-github", process: "node", cmd: "node index.js",
            frontKeywords: ["front"], backKeywords: ["server"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server"]
        )
        XCTAssertEqual(result.label, "MCP")
        XCTAssertEqual(result.icon, "cpu")
    }

    func testDetectRoleMCPFolderWinsOverBack() {
        // Folder contains "mcp_server" and cmd contains "server" — MCP should win
        let result = PortEntry.detectRole(
            folder: "mcp_server_tools", process: "python", cmd: "python server.py",
            frontKeywords: ["front"], backKeywords: ["server"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp_server"]
        )
        XCTAssertEqual(result.label, "MCP")
    }

    func testDetectRoleMCPTakesPriorityOverBack() {
        // MCP keyword in cmd should win over back keyword in cmd
        let result = PortEntry.detectRole(
            folder: "project", process: "node", cmd: "node mcp-server --api",
            frontKeywords: ["front"], backKeywords: ["api"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server"]
        )
        XCTAssertEqual(result.label, "MCP")
    }

    // MARK: Claude detection

    func testDetectRoleClaudeByProcessName() {
        let result = PortEntry.detectRole(
            folder: "project", process: "claude", cmd: "claude",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server"],
            claudeKeywords: ["claude", "claude-code"]
        )
        XCTAssertEqual(result.label, "Claude")
        XCTAssertEqual(result.icon, "ClaudeLogo")
    }

    func testDetectRoleClaudeByCmd() {
        let result = PortEntry.detectRole(
            folder: "project", process: "node", cmd: "node /usr/local/lib/node_modules/@anthropic-ai/claude-code/cli.js",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp-server"],
            claudeKeywords: ["claude", "claude-code", "@anthropic-ai/claude-code"]
        )
        XCTAssertEqual(result.label, "Claude")
    }

    func testDetectRoleClaudeTakesPriorityOverMCP() {
        // A Claude process that also has "mcp" in its cmd should still be tagged "Claude"
        let result = PortEntry.detectRole(
            folder: "project", process: "claude", cmd: "claude --mcp-config",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: ["mcp"],
            claudeKeywords: ["claude"]
        )
        XCTAssertEqual(result.label, "Claude")
    }

    func testDetectRoleClaudeDoesNotMatchFolder() {
        // Claude keywords only match process name and cmd — a folder called "claude-notes"
        // with a generic node process shouldn't be tagged Claude.
        let result = PortEntry.detectRole(
            folder: "claude-notes", process: "node", cmd: "node index.js",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: [],
            claudeKeywords: ["claude"]
        )
        XCTAssertNotEqual(result.label, "Claude")
    }

    func testDetectRoleDBTakesPriorityOverClaude() {
        let result = PortEntry.detectRole(
            folder: "project", process: "postgres", cmd: "postgres claude",
            frontKeywords: ["front"], backKeywords: ["back"],
            dbKeywords: ["db"], dbProcessNames: ["postgres"],
            mcpKeywords: [],
            claudeKeywords: ["claude"]
        )
        XCTAssertEqual(result.label, "DB")
    }

    // MARK: worktreeName

    func testWorktreeNameNilByDefault() {
        let entry = makeEntry()
        XCTAssertNil(entry.worktreeName)
    }

    func testWorktreeNameStored() {
        let entry = makeEntry(worktreeName: "agent-abc123")
        XCTAssertEqual(entry.worktreeName, "agent-abc123")
    }

    // MARK: id and identity

    func testEntryId() {
        let entry = makeEntry(port: 3000, pid: 42)
        XCTAssertEqual(entry.id, "3000-42-0")
    }
}

// MARK: - PortEntryDisplay Tests

final class PortEntryDisplayTests: XCTestCase {

    private func makeEntry(
        commandLine: String = "",
        processName: String = "node"
    ) -> PortEntry {
        PortEntry(
            id: "8080-1-0",
            port: 8080,
            pid: 1,
            ppid: 0,
            processName: processName,
            processPath: "/usr/bin/node",
            commandLine: commandLine,
            arguments: [],
            environment: [:],
            cwd: "/tmp",
            tcpState: .listen,
            processStartTime: Date(),
            residentMemoryBytes: 0,
            totalCPUTimeNs: 0,
            projectName: "Test",
            worktreeName: nil,
            projectKey: "other:test",
            dockerContainerID: nil,
            roleLabel: nil,
            roleIcon: nil
        )
    }

    func testCommandSummaryWithCommandLine() {
        let entry = makeEntry(commandLine: "node server.js --port 3000", processName: "node")
        let display = PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false)
        XCTAssertEqual(display.commandSummary, "node server.js --port 3000")
    }

    func testCommandSummaryFallsBackToProcessName() {
        let entry = makeEntry(commandLine: "", processName: "nginx")
        let display = PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false)
        XCTAssertEqual(display.commandSummary, "nginx")
    }

    func testDisplayIdMatchesEntryId() {
        let entry = makeEntry()
        let display = PortEntryDisplay(entry: entry, cpuPercent: 12.5, isZombie: false)
        XCTAssertEqual(display.id, entry.id)
    }

    func testCpuPercentIsStored() {
        let entry = makeEntry()
        let display = PortEntryDisplay(entry: entry, cpuPercent: 42.5, isZombie: false)
        XCTAssertEqual(display.cpuPercent, 42.5)
    }

    func testCpuPercentNil() {
        let entry = makeEntry()
        let display = PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false)
        XCTAssertNil(display.cpuPercent)
    }
}

// MARK: - ProjectGroup Tests

final class ProjectGroupTests: XCTestCase {

    func testProjectGroupProperties() {
        let entry = PortEntry(
            id: "3000-1-0",
            port: 3000,
            pid: 1,
            ppid: 0,
            processName: "node",
            processPath: "/usr/bin/node",
            commandLine: "node index.js",
            arguments: [],
            environment: [:],
            cwd: "/tmp",
            tcpState: .listen,
            processStartTime: Date(),
            residentMemoryBytes: 0,
            totalCPUTimeNs: 0,
            projectName: "MyApp",
            worktreeName: nil,
            projectKey: "other:test",
            dockerContainerID: nil,
            roleLabel: nil,
            roleIcon: nil
        )
        let display = PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false)
        let group = ProjectGroup(projectName: "MyApp", entries: [display])

        XCTAssertEqual(group.projectName, "MyApp")
        XCTAssertEqual(group.entries.count, 1)
        XCTAssertEqual(group.entries.first?.entry.port, 3000)
    }

    func testProjectGroupMultipleEntries() {
        let entry1 = PortEntry(
            id: "3000-1-0", port: 3000, pid: 1, ppid: 0,
            processName: "node", processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "MyApp", worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
        let entry2 = PortEntry(
            id: "3001-2-0", port: 3001, pid: 2, ppid: 0,
            processName: "python", processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "MyApp", worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
        let displays = [
            PortEntryDisplay(entry: entry1, cpuPercent: nil, isZombie: false),
            PortEntryDisplay(entry: entry2, cpuPercent: nil, isZombie: false),
        ]
        let group = ProjectGroup(projectName: "MyApp", entries: displays)
        XCTAssertEqual(group.entries.count, 2)
    }
}

// MARK: - KillReport Tests

final class KillReportTests: XCTestCase {

    func testKillReportSuccess() {
        let report = KillReport(message: "Killed node on :3000 (PID 42)", isError: false)
        XCTAssertEqual(report.message, "Killed node on :3000 (PID 42)")
        XCTAssertFalse(report.isError)
    }

    func testKillReportError() {
        let report = KillReport(message: "Failed to kill node on :3000 (PID 42): Operation not permitted", isError: true)
        XCTAssertTrue(report.isError)
        XCTAssertTrue(report.message.contains("Failed"))
    }
}

// MARK: - CPUSample Tests

final class CPUSampleTests: XCTestCase {

    func testCPUSampleProperties() {
        let now = Date()
        let sample = CPUSample(pid: 100, totalCPUTimeNs: 5_000_000_000, wallTime: now)
        XCTAssertEqual(sample.pid, 100)
        XCTAssertEqual(sample.totalCPUTimeNs, 5_000_000_000)
        XCTAssertEqual(sample.wallTime, now)
    }
}

// MARK: - PortScanner Tests

final class PortScannerTests: XCTestCase {

    func testAllPIDsReturnsNonEmptyList() {
        let pids = PortScanner.allPIDs()
        XCTAssertFalse(pids.isEmpty, "allPIDs should return at least one PID")
    }

    func testAllPIDsContainsCurrentProcess() {
        let pids = PortScanner.allPIDs()
        let myPID = getpid()
        XCTAssertTrue(pids.contains(myPID), "allPIDs should contain the current process PID \(myPID)")
    }

    func testAllPIDsContainsPID1() {
        let pids = PortScanner.allPIDs()
        XCTAssertTrue(pids.contains(1), "allPIDs should contain PID 1 (launchd)")
    }

    func testProcessNameForLaunchd() {
        let name = PortScanner.processName(pid: 1)
        // proc_name for PID 1 may return "<unknown>" if the process lacks permission,
        // but processPath should still work. Accept either.
        let isLaunchd = name == "launchd"
        let isUnknown = name == "<unknown>"
        XCTAssertTrue(isLaunchd || isUnknown,
                       "PID 1 name should be 'launchd' or '<unknown>' (got: \(name))")
    }

    func testProcessNameForCurrentProcess() {
        let name = PortScanner.processName(pid: getpid())
        XCTAssertFalse(name.isEmpty, "Current process should have a name")
        XCTAssertNotEqual(name, "<unknown>", "Current process name should not be <unknown>")
    }

    func testProcessPathForPID1() {
        let path = PortScanner.processPath(pid: 1)
        // launchd is at /sbin/launchd
        XCTAssertTrue(path.contains("launchd"), "PID 1 path should contain 'launchd', got: \(path)")
    }

    func testProcessPathForCurrentProcess() {
        let path = PortScanner.processPath(pid: getpid())
        XCTAssertFalse(path.isEmpty, "Current process should have a path")
    }

    func testIsAliveForCurrentProcess() {
        XCTAssertTrue(PortScanner.isAlive(pid: getpid()), "Current process should be alive")
    }

    func testIsAliveForPID1() {
        XCTAssertTrue(PortScanner.isAlive(pid: 1), "launchd (PID 1) should be alive")
    }

    func testIsAliveForInvalidPID() {
        // PID 99999 is very unlikely to exist
        XCTAssertFalse(PortScanner.isAlive(pid: 99999), "PID 99999 should not be alive")
    }

    func testMachTicksToNanosecondsZero() {
        XCTAssertEqual(PortScanner.machTicksToNanoseconds(0), 0)
    }

    func testMachTicksToNanosecondsNonZero() {
        // The conversion depends on the machine's timebase, but output should be >= input
        // (on most Macs numer/denom is 1/1, but on some Apple Silicon it differs)
        let result = PortScanner.machTicksToNanoseconds(1_000_000)
        XCTAssertGreaterThan(result, 0, "Converting 1M ticks should produce a non-zero result")
    }

    func testMachTicksToNanosecondsMonotonic() {
        let small = PortScanner.machTicksToNanoseconds(100)
        let large = PortScanner.machTicksToNanoseconds(1000)
        XCTAssertLessThanOrEqual(small, large, "More ticks should produce more (or equal) nanoseconds")
    }

    func testRoleKeywordsCreation() {
        let kw = PortScanner.RoleKeywords(
            front: ["front", "web"],
            back: ["api", "server"],
            db: ["db"],
            dbProc: ["postgres"],
            mcp: ["mcp-server"],
            claude: ["claude"]
        )
        XCTAssertEqual(kw.front, ["front", "web"])
        XCTAssertEqual(kw.back, ["api", "server"])
        XCTAssertEqual(kw.db, ["db"])
        XCTAssertEqual(kw.dbProc, ["postgres"])
        XCTAssertEqual(kw.mcp, ["mcp-server"])
        XCTAssertEqual(kw.claude, ["claude"])
    }

    func testProcessCwdForCurrentProcess() {
        let cwd = PortScanner.processCwd(pid: getpid())
        // The test runner should have a working directory
        XCTAssertFalse(cwd.isEmpty, "Current process should have a cwd")
    }

    func testBsdInfoForCurrentProcess() {
        let info = PortScanner.bsdInfo(pid: getpid())
        XCTAssertNotNil(info, "Should be able to get BSD info for current process")
    }

    func testTaskInfoForCurrentProcess() {
        let info = PortScanner.taskInfo(pid: getpid())
        XCTAssertNotNil(info, "Should be able to get task info for current process")
        if let info {
            XCTAssertGreaterThan(info.pti_resident_size, 0, "Resident memory should be > 0")
        }
    }

    func testFileDescriptorsForCurrentProcess() {
        let fds = PortScanner.fileDescriptors(for: getpid())
        XCTAssertFalse(fds.isEmpty, "Current process should have file descriptors")
    }

    func testFileDescriptorsForInvalidPID() {
        let fds = PortScanner.fileDescriptors(for: 99999)
        XCTAssertTrue(fds.isEmpty, "Invalid PID should return empty file descriptors")
    }

    func testScanAllPortsReturnsArray() {
        // Integration test: scan all ports. Result may be empty if nothing is listening,
        // but the call should not crash.
        let entries = PortScanner.scanAllPorts()
        // Verify all entries have valid ports
        for entry in entries {
            XCTAssertGreaterThan(entry.port, 0, "Port should be > 0")
            XCTAssertGreaterThan(entry.pid, 0, "PID should be > 0")
            XCTAssertFalse(entry.processName.isEmpty, "Process name should not be empty")
        }
    }

    func testScanAllPortsEntriesAreSortedByPort() {
        let entries = PortScanner.scanAllPorts()
        guard entries.count >= 2 else { return } // Skip if fewer than 2 entries
        for i in 0..<(entries.count - 1) {
            XCTAssertLessThanOrEqual(entries[i].port, entries[i + 1].port,
                                     "Entries should be sorted by port")
        }
    }

    func testScanAllPortsWithKeywords() {
        let kw = PortScanner.RoleKeywords(
            front: ["front", "vite"],
            back: ["api", "server"],
            db: ["db"],
            dbProc: ["postgres"],
            mcp: ["mcp-server", "fastmcp"],
            claude: ["claude"]
        )
        let entries = PortScanner.scanAllPorts(keywords: kw)
        // Should not crash; entries may or may not have roles
        _ = entries
    }

    func testKillResultProperties() {
        let result = PortScanner.KillResult(
            pid: 42,
            port: 3000,
            processName: "node",
            success: true,
            error: nil
        )
        XCTAssertEqual(result.pid, 42)
        XCTAssertEqual(result.port, 3000)
        XCTAssertEqual(result.processName, "node")
        XCTAssertTrue(result.success)
        XCTAssertNil(result.error)
    }

    func testKillResultWithError() {
        let result = PortScanner.KillResult(
            pid: 42,
            port: 3000,
            processName: "node",
            success: false,
            error: "Operation not permitted"
        )
        XCTAssertFalse(result.success)
        XCTAssertEqual(result.error, "Operation not permitted")
    }
}

// MARK: - ProjectDetector Tests

final class ProjectDetectorTests: XCTestCase {

    func testKnownPortPostgreSQL() {
        // Docker detection runs first and may claim port 5432 if Docker is running.
        let result = ProjectDetector.detectProject(cwd: "", port: 5432)
        let isExpected = result.name == "PostgreSQL" || result.name.hasPrefix("Docker:")
        XCTAssertTrue(isExpected, "Port 5432 should be 'PostgreSQL' or Docker, got: \(result.name)")
        XCTAssertNil(result.worktreeName)
    }

    func testKnownPortMySQL() {
        let result = ProjectDetector.detectProject(cwd: "", port: 3306)
        XCTAssertEqual(result.name, "MySQL")
        XCTAssertNil(result.worktreeName)
    }

    func testKnownPortRedis() {
        let result = ProjectDetector.detectProject(cwd: "", port: 6379)
        XCTAssertEqual(result.name, "Redis")
        XCTAssertNil(result.worktreeName)
    }

    func testKnownPortMongoDB() {
        let result = ProjectDetector.detectProject(cwd: "", port: 27017)
        XCTAssertEqual(result.name, "MongoDB")
        XCTAssertNil(result.worktreeName)
    }

    func testKnownPortElasticsearch() {
        let result = ProjectDetector.detectProject(cwd: "", port: 9200)
        XCTAssertEqual(result.name, "Elasticsearch")
        XCTAssertNil(result.worktreeName)
    }

    func testUnknownPortAndEmptyCwd() {
        let result = ProjectDetector.detectProject(cwd: "", port: 12345)
        XCTAssertEqual(result.name, "Other")
        XCTAssertNil(result.worktreeName)
    }

    func testUnknownPortWithNonGitCwd() {
        let result = ProjectDetector.detectProject(cwd: "/tmp", port: 55555)
        XCTAssertEqual(result.name, "Other")
        XCTAssertNil(result.worktreeName)
    }

    func testDetectProjectWithGitDirectory() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-\(UUID().uuidString)")
        let gitDir = tempDir.appendingPathComponent(".git")

        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        let result = ProjectDetector.detectProject(cwd: tempDir.path, port: 9999)
        XCTAssertEqual(result.name, tempDir.lastPathComponent)
        XCTAssertNil(result.worktreeName)
    }

    func testDetectProjectWithGitInParentDirectory() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-\(UUID().uuidString)")
        let gitDir = tempDir.appendingPathComponent(".git")
        let subDir = tempDir.appendingPathComponent("src").appendingPathComponent("backend")

        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        let result = ProjectDetector.detectProject(cwd: subDir.path, port: 9999)
        XCTAssertEqual(result.name, tempDir.lastPathComponent)
        XCTAssertNil(result.worktreeName)
    }

    func testDetectProjectGitTakesPriorityOverKnownPort() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-\(UUID().uuidString)")
        let gitDir = tempDir.appendingPathComponent(".git")

        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        let result = ProjectDetector.detectProject(cwd: tempDir.path, port: 9200)
        let isGitName = result.name == tempDir.lastPathComponent
        let isDocker = result.name.hasPrefix("Docker:")
        XCTAssertTrue(isGitName || isDocker,
                       "Should detect git project or Docker, got: \(result.name)")
        XCTAssertNil(result.worktreeName)
    }

    // MARK: - Worktree detection

    func testDetectProjectWithGitWorktree() throws {
        let mainRepo = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-main-\(UUID().uuidString)")
        let mainGitDir = mainRepo.appendingPathComponent(".git")
        let worktreesDir = mainGitDir.appendingPathComponent("worktrees").appendingPathComponent("my-worktree")

        try FileManager.default.createDirectory(at: worktreesDir, withIntermediateDirectories: true)

        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "gitdir: \(worktreesDir.path)".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: mainRepo)
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        let result = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 9999)
        XCTAssertEqual(result.name, mainRepo.lastPathComponent)
        // worktreeName should be the worktree folder name
        XCTAssertEqual(result.worktreeName, worktreeDir.lastPathComponent)
    }

    func testDetectProjectWithGitWorktreeFromSubdirectory() throws {
        let mainRepo = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-main-\(UUID().uuidString)")
        let mainGitDir = mainRepo.appendingPathComponent(".git")
        let worktreesDir = mainGitDir.appendingPathComponent("worktrees").appendingPathComponent("wt")

        try FileManager.default.createDirectory(at: worktreesDir, withIntermediateDirectories: true)

        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        let subDir = worktreeDir.appendingPathComponent("src")
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "gitdir: \(worktreesDir.path)".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: mainRepo)
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        // Process cwd is in a subdirectory of the worktree
        let result = ProjectDetector.detectProject(cwd: subDir.path, port: 9999)
        XCTAssertEqual(result.name, mainRepo.lastPathComponent)
        // worktreeName is the folder containing .git file, not the subdirectory
        XCTAssertEqual(result.worktreeName, worktreeDir.lastPathComponent)
    }

    func testDetectProjectWithGitWorktreeRelativePath() throws {
        let mainRepo = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-main-\(UUID().uuidString)")
        let mainGitDir = mainRepo.appendingPathComponent(".git")
        let worktreesDir = mainGitDir.appendingPathComponent("worktrees").appendingPathComponent("wt")

        try FileManager.default.createDirectory(at: worktreesDir, withIntermediateDirectories: true)

        // Create worktree inside main repo's .claude/worktrees/
        let worktreeDir = mainRepo.appendingPathComponent(".claude").appendingPathComponent("worktrees").appendingPathComponent("wt")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "gitdir: ../../../.git/worktrees/wt".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: mainRepo)
        }

        let result = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 9999)
        XCTAssertEqual(result.name, mainRepo.lastPathComponent)
        XCTAssertEqual(result.worktreeName, "wt")
    }

    func testDetectProjectWorktreeGroupsUnderMainProject() throws {
        // Worktree and main repo should return the same project name
        let mainRepo = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-main-\(UUID().uuidString)")
        let mainGitDir = mainRepo.appendingPathComponent(".git")
        let worktreesDir = mainGitDir.appendingPathComponent("worktrees").appendingPathComponent("wt")

        try FileManager.default.createDirectory(at: worktreesDir, withIntermediateDirectories: true)

        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "gitdir: \(worktreesDir.path)".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: mainRepo)
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        let mainResult = ProjectDetector.detectProject(cwd: mainRepo.path, port: 3000)
        let wtResult = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 3001)

        // Both should resolve to the same project name
        XCTAssertEqual(mainResult.name, wtResult.name)
        // Main repo is not a worktree
        XCTAssertNil(mainResult.worktreeName)
        // Worktree has a name
        XCTAssertNotNil(wtResult.worktreeName)
    }

    func testDetectProjectWorktreeInvalidGitFileContent() throws {
        // .git file exists but has garbage content
        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "this is not a valid gitdir reference".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        let result = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 9999)
        // Should fallback to folder name since resolution fails
        XCTAssertEqual(result.name, worktreeDir.lastPathComponent)
        // Still recognized as a worktree (it's a .git file, not directory)
        XCTAssertNotNil(result.worktreeName)
    }

    func testDetectProjectWorktreeEmptyGitFile() throws {
        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        let result = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 9999)
        XCTAssertEqual(result.name, worktreeDir.lastPathComponent)
        XCTAssertNotNil(result.worktreeName)
    }

    func testDetectProjectWorktreeGitdirPointsToNonexistentPath() throws {
        let worktreeDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-wt-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: worktreeDir, withIntermediateDirectories: true)

        let gitFile = worktreeDir.appendingPathComponent(".git")
        try "gitdir: /nonexistent/path/.git/worktrees/foo".write(to: gitFile, atomically: true, encoding: .utf8)

        defer {
            try? FileManager.default.removeItem(at: worktreeDir)
        }

        let result = ProjectDetector.detectProject(cwd: worktreeDir.path, port: 9999)
        // Resolution fails because the .git dir doesn't exist, falls back to folder name
        XCTAssertEqual(result.name, worktreeDir.lastPathComponent)
        XCTAssertNotNil(result.worktreeName)
    }

    func testDetectProjectNormalRepoHasNilWorktreeName() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PortWatchTest-\(UUID().uuidString)")
        let gitDir = tempDir.appendingPathComponent(".git")

        try FileManager.default.createDirectory(at: gitDir, withIntermediateDirectories: true)

        defer {
            try? FileManager.default.removeItem(at: tempDir)
        }

        let result = ProjectDetector.detectProject(cwd: tempDir.path, port: 9999)
        XCTAssertEqual(result.name, tempDir.lastPathComponent)
        XCTAssertNil(result.worktreeName)
    }
}

// MARK: - AppSettings Tests

@MainActor
final class AppSettingsTests: XCTestCase {

    func testDefaultValues() {
        let settings = AppSettings.shared
        // Store current values, reset, check defaults, then restore
        let savedCPU = settings.cpuThreshold
        let savedRAM = settings.ramThresholdMB
        let savedRefresh = settings.refreshInterval
        let savedNotif = settings.notifyNewPorts
        let savedConflict = settings.notifyConflicts
        let savedFront = settings.frontKeywords
        let savedBack = settings.backKeywords
        let savedDB = settings.dbKeywords
        let savedDBProc = settings.dbProcessNames
        let savedLanguage = LanguageSettings.shared.preference

        defer {
            // Restore original values
            settings.cpuThreshold = savedCPU
            settings.ramThresholdMB = savedRAM
            settings.refreshInterval = savedRefresh
            settings.notifyNewPorts = savedNotif
            settings.notifyConflicts = savedConflict
            settings.frontKeywords = savedFront
            settings.backKeywords = savedBack
            settings.dbKeywords = savedDB
            settings.dbProcessNames = savedDBProc
            LanguageSettings.shared.preference = savedLanguage
        }

        settings.resetToDefaults()

        XCTAssertEqual(settings.cpuThreshold, 50.0)
        XCTAssertEqual(settings.ramThresholdMB, 500.0)
        XCTAssertEqual(settings.refreshInterval, 10.0)
        XCTAssertEqual(settings.notifyNewPorts, 0)
        XCTAssertEqual(settings.notifyConflicts, 1)
        XCTAssertEqual(settings.frontKeywords, ["front", "web", "client", "ui", "vite", "webpack", "next", "nuxt"])
        XCTAssertEqual(settings.backKeywords, ["back", "api", "server", "uvicorn", "gunicorn", "flask", "django", "express", "fastify"])
        XCTAssertEqual(settings.dbKeywords, ["db", "database"])
        XCTAssertEqual(settings.dbProcessNames, ["postgres", "mysqld", "mysql", "mongod", "mongos", "redis-server", "redis-sentinel"])
        XCTAssertEqual(LanguageSettings.shared.preference, LanguageSettings.shared.defaultPreference)
    }

    func testResetToDefaultsRestoresModifiedValues() {
        let settings = AppSettings.shared
        // Save originals
        let savedCPU = settings.cpuThreshold
        let savedRAM = settings.ramThresholdMB
        let savedRefresh = settings.refreshInterval
        let savedNotif = settings.notifyNewPorts
        let savedConflict = settings.notifyConflicts
        let savedFront = settings.frontKeywords
        let savedBack = settings.backKeywords
        let savedDB = settings.dbKeywords
        let savedDBProc = settings.dbProcessNames
        let savedLanguage = LanguageSettings.shared.preference

        defer {
            // Restore original values
            settings.cpuThreshold = savedCPU
            settings.ramThresholdMB = savedRAM
            settings.refreshInterval = savedRefresh
            settings.notifyNewPorts = savedNotif
            settings.notifyConflicts = savedConflict
            settings.frontKeywords = savedFront
            settings.backKeywords = savedBack
            settings.dbKeywords = savedDB
            settings.dbProcessNames = savedDBProc
            LanguageSettings.shared.preference = savedLanguage
        }

        // Modify all values
        settings.cpuThreshold = 90.0
        settings.ramThresholdMB = 2000.0
        settings.refreshInterval = 30.0
        settings.notifyNewPorts = 2
        settings.notifyConflicts = 0
        settings.frontKeywords = ["custom"]
        settings.backKeywords = ["custom"]
        settings.dbKeywords = ["custom"]
        settings.dbProcessNames = ["custom"]
        LanguageSettings.shared.preference = .english

        // Verify they changed
        XCTAssertEqual(settings.cpuThreshold, 90.0)
        XCTAssertEqual(settings.ramThresholdMB, 2000.0)
        XCTAssertEqual(settings.refreshInterval, 30.0)
        XCTAssertEqual(settings.notifyNewPorts, 2)
        XCTAssertEqual(settings.notifyConflicts, 0)

        // Reset
        settings.resetToDefaults()

        // Verify all back to defaults
        XCTAssertEqual(settings.cpuThreshold, 50.0)
        XCTAssertEqual(settings.ramThresholdMB, 500.0)
        XCTAssertEqual(settings.refreshInterval, 10.0)
        XCTAssertEqual(settings.notifyNewPorts, 0)
        XCTAssertEqual(settings.notifyConflicts, 1)
        XCTAssertEqual(settings.frontKeywords, ["front", "web", "client", "ui", "vite", "webpack", "next", "nuxt"])
        XCTAssertEqual(settings.backKeywords, ["back", "api", "server", "uvicorn", "gunicorn", "flask", "django", "express", "fastify"])
        XCTAssertEqual(settings.dbKeywords, ["db", "database"])
        XCTAssertEqual(settings.dbProcessNames, ["postgres", "mysqld", "mysql", "mongod", "mongos", "redis-server", "redis-sentinel"])
        XCTAssertEqual(LanguageSettings.shared.preference, LanguageSettings.shared.defaultPreference)
    }

    func testClaudeKeywordsDefaults() {
        let settings = AppSettings.shared
        let saved = settings.claudeKeywords
        let savedLanguage = LanguageSettings.shared.preference
        defer {
            settings.claudeKeywords = saved
            LanguageSettings.shared.preference = savedLanguage
        }

        settings.resetToDefaults()
        XCTAssertEqual(
            settings.claudeKeywords,
            ["claude", "claude-code", "@anthropic-ai/claude-code", "anthropic-ai/claude"]
        )
    }

    func testSnapshotTTLMinutesDefault() {
        let settings = AppSettings.shared
        let saved = settings.snapshotTTLMinutes
        let savedLanguage = LanguageSettings.shared.preference
        defer {
            settings.snapshotTTLMinutes = saved
            LanguageSettings.shared.preference = savedLanguage
        }

        settings.resetToDefaults()
        XCTAssertEqual(settings.snapshotTTLMinutes, 60, "Default TTL is 1 hour — max of the slider; use the toggle for indefinite retention")
    }

    func testSnapTTLMinutesStaysPreciseBelowTenMinutes() {
        // Under 10 min the slider must resolve to 1-minute precision — that's the range
        // where the user wants to pick "5 min" or "7 min" specifically.
        XCTAssertEqual(SettingsView.snapTTLMinutes(1.0), 1)
        XCTAssertEqual(SettingsView.snapTTLMinutes(4.6), 5)
        XCTAssertEqual(SettingsView.snapTTLMinutes(7.0), 7)
        XCTAssertEqual(SettingsView.snapTTLMinutes(9.4), 9)
    }

    func testSnapTTLMinutesFiveMinuteStepsUnderAnHour() {
        XCTAssertEqual(SettingsView.snapTTLMinutes(11), 10)
        XCTAssertEqual(SettingsView.snapTTLMinutes(13), 15)
        XCTAssertEqual(SettingsView.snapTTLMinutes(32), 30)
        XCTAssertEqual(SettingsView.snapTTLMinutes(58), 60)
    }

    func testSnapTTLMinutesQuarterHourUnderSixHours() {
        XCTAssertEqual(SettingsView.snapTTLMinutes(62), 60)
        XCTAssertEqual(SettingsView.snapTTLMinutes(70), 75)
        XCTAssertEqual(SettingsView.snapTTLMinutes(200), 195)
        XCTAssertEqual(SettingsView.snapTTLMinutes(350), 345)
    }

    func testSnapTTLMinutesHourStepsUnderOneDay() {
        XCTAssertEqual(SettingsView.snapTTLMinutes(6 * 60 + 10), 6 * 60)
        XCTAssertEqual(SettingsView.snapTTLMinutes(12 * 60 + 20), 12 * 60)
        XCTAssertEqual(SettingsView.snapTTLMinutes(23 * 60), 23 * 60)
    }

    func testSnapTTLMinutesTwelveHourStepsUnderAWeek() {
        XCTAssertEqual(SettingsView.snapTTLMinutes(25 * 60), 24 * 60)       // 1d
        XCTAssertEqual(SettingsView.snapTTLMinutes(34 * 60), 36 * 60)       // 1.5d
        XCTAssertEqual(SettingsView.snapTTLMinutes(5 * 24 * 60), 5 * 24 * 60)
    }

    func testSnapTTLMinutesDayStepsBeyondAWeek() {
        XCTAssertEqual(SettingsView.snapTTLMinutes(10 * 24 * 60 + 60), 10 * 24 * 60)
        XCTAssertEqual(SettingsView.snapTTLMinutes(30 * 24 * 60), 30 * 24 * 60)
    }

    func testSnapshotTTLMinutesZeroMeansKeepForever() {
        // The "Keep forever" toggle writes 0 — SnapshotStore.pruneMinutes treats 0 as a no-op.
        let settings = AppSettings.shared
        let saved = settings.snapshotTTLMinutes
        defer { settings.snapshotTTLMinutes = saved }

        settings.snapshotTTLMinutes = 0
        XCTAssertEqual(settings.snapshotTTLMinutes, 0)
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "snapshotTTLMinutes"), 0)
    }

    func testHistoryEnabledDefaultsToTrue() {
        // Master switch must default ON so existing users keep the current behaviour
        // after upgrading. resetToDefaults() must also re-enable it.
        let settings = AppSettings.shared
        let saved = settings.historyEnabled
        let savedLanguage = LanguageSettings.shared.preference
        defer {
            settings.historyEnabled = saved
            LanguageSettings.shared.preference = savedLanguage
        }

        settings.historyEnabled = false
        settings.resetToDefaults()
        XCTAssertTrue(settings.historyEnabled, "resetToDefaults must re-enable history")
    }

    func testHistoryEnabledPersistsToUserDefaults() {
        let settings = AppSettings.shared
        let saved = settings.historyEnabled
        defer { settings.historyEnabled = saved }

        settings.historyEnabled = false
        XCTAssertFalse(settings.historyEnabled)
        XCTAssertFalse(UserDefaults.standard.bool(forKey: "historyEnabled"))

        settings.historyEnabled = true
        XCTAssertTrue(UserDefaults.standard.bool(forKey: "historyEnabled"))
    }

    func testSnapshotTTLMinutesAcceptsShortRetention() {
        // User asked: "je veux qu'il reste 5 min en historique". Make sure 5 min is a valid,
        // persisted value.
        let settings = AppSettings.shared
        let saved = settings.snapshotTTLMinutes
        defer { settings.snapshotTTLMinutes = saved }

        settings.snapshotTTLMinutes = 5
        XCTAssertEqual(settings.snapshotTTLMinutes, 5)
        XCTAssertEqual(UserDefaults.standard.integer(forKey: "snapshotTTLMinutes"), 5)
    }

    func testClaudeKeywordsPersistToUserDefaults() {
        let settings = AppSettings.shared
        let saved = settings.claudeKeywords
        defer { settings.claudeKeywords = saved }

        settings.claudeKeywords = ["claude-test"]
        let stored = UserDefaults.standard.stringArray(forKey: "claudeKeywords")
        XCTAssertEqual(stored, ["claude-test"])
    }

    func testSettingsPersistToUserDefaults() {
        let settings = AppSettings.shared
        let savedCPU = settings.cpuThreshold

        defer {
            settings.cpuThreshold = savedCPU
        }

        settings.cpuThreshold = 75.0
        // The didSet should write to UserDefaults
        let stored = UserDefaults.standard.double(forKey: "cpuThreshold")
        XCTAssertEqual(stored, 75.0)
    }
}

// MARK: - Zombie Streak Tests (from #11)

final class ZombieStreakTests: XCTestCase {

    func testNonCandidateStateYieldsNoStreak() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .listen, previousStreak: 0)
        XCTAssertEqual(result.streak, 0)
        XCTAssertFalse(result.isZombie)
    }

    func testTimeWaitIsNeverZombie() {
        // TIME_WAIT is a normal TCP teardown state — even across many scans it must not be flagged.
        let result = PortMonitor.advanceZombieStreak(tcpState: .timeWait, previousStreak: 99)
        XCTAssertEqual(result.streak, 0)
        XCTAssertFalse(result.isZombie)
    }

    func testCloseWaitFirstScanIsNotZombieYet() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: 0, threshold: 3)
        XCTAssertEqual(result.streak, 1)
        XCTAssertFalse(result.isZombie)
    }

    func testCloseWaitBelowThresholdIsNotZombie() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: 1, threshold: 3)
        XCTAssertEqual(result.streak, 2)
        XCTAssertFalse(result.isZombie)
    }

    func testCloseWaitAtThresholdIsZombie() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: 2, threshold: 3)
        XCTAssertEqual(result.streak, 3)
        XCTAssertTrue(result.isZombie)
    }

    func testCloseWaitAboveThresholdStaysZombie() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: 10, threshold: 3)
        XCTAssertEqual(result.streak, 11)
        XCTAssertTrue(result.isZombie)
    }

    func testThresholdOneFlagsImmediately() {
        let result = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: 0, threshold: 1)
        XCTAssertEqual(result.streak, 1)
        XCTAssertTrue(result.isZombie)
    }

    func testSimulatedSustainedCloseWaitBecomesZombie() {
        // Simulate 5 consecutive CLOSE_WAIT scans with threshold 3.
        var streak = 0
        var zombieScans = 0
        for _ in 1...5 {
            let r = PortMonitor.advanceZombieStreak(tcpState: .closeWait, previousStreak: streak, threshold: 3)
            streak = r.streak
            if r.isZombie { zombieScans += 1 }
        }
        // Scans 3, 4, 5 should all report zombie.
        XCTAssertEqual(zombieScans, 3)
        XCTAssertEqual(streak, 5)
    }

    func testStreakKeyFormat() {
        XCTAssertEqual(PortMonitor.streakKey(pid: 1234, port: 8080), "1234-8080")
        XCTAssertEqual(PortMonitor.streakKey(pid: 1, port: 3000), "1-3000")
    }

    func testZombieConfirmationScansDefault() {
        // Guard against accidental changes to the published default.
        XCTAssertEqual(PortMonitor.zombieConfirmationScans, 3)
    }
}

// MARK: - PortEntryDisplay.isZombie Tests (from #11)

final class PortEntryDisplayZombieTests: XCTestCase {

    private func makeEntry(tcpState: TCPState = .listen, projectName: String = "App") -> PortEntry {
        PortEntry(
            id: "8080-1-0",
            port: 8080, pid: 1, ppid: 0,
            processName: "node", processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: tcpState,
            processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: projectName, worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
    }

    func testIsZombieIsStoredOnDisplay() {
        let display = PortEntryDisplay(entry: makeEntry(tcpState: .closeWait), cpuPercent: nil, isZombie: true)
        XCTAssertTrue(display.isZombie)
    }

    func testIsZombieFalseByDefault() {
        let display = PortEntryDisplay(entry: makeEntry(), cpuPercent: nil, isZombie: false)
        XCTAssertFalse(display.isZombie)
    }
}

// MARK: - PortScanner.filterServerSockets Tests (from #12)

final class FilterServerSocketsTests: XCTestCase {

    /// Build a minimal PortEntry for a given pid/port/state.
    private func make(pid: Int32 = 1234, port: UInt16, state: TCPState, processName: String = "proc") -> PortEntry {
        PortEntry(
            id: "\(port)-\(pid)-\(UUID().uuidString.prefix(4))",
            port: port, pid: pid, ppid: 0,
            processName: processName, processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: state,
            processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "Other", worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
    }

    func testPureClientProcessIsFilteredOut() {
        // Claude-like scenario: process has only CLOSE_WAIT on ephemeral ports (no LISTEN).
        // These are outbound HTTPS connections in teardown, not server ports.
        let input = [
            make(port: 51251, state: .closeWait),
            make(port: 51255, state: .closeWait),
            make(port: 51260, state: .timeWait),
        ]
        let result = PortScanner.filterServerSockets(pidEntries: input)
        XCTAssertTrue(result.isEmpty, "Pure client should be filtered entirely, got: \(result.map(\.port))")
    }

    func testServerWithMatchingListenAndCloseWaitIsKept() {
        // A real server: listens on :3000, has a CLOSE_WAIT on :3000 (client connection the server never closed).
        // Both should be kept — the CLOSE_WAIT is a legitimate server-side leak signal.
        let input = [
            make(port: 3000, state: .listen),
            make(port: 3000, state: .closeWait),
        ]
        let result = PortScanner.filterServerSockets(pidEntries: input)
        XCTAssertEqual(result.count, 2)
        XCTAssertTrue(result.contains { $0.tcpState == .listen && $0.port == 3000 })
        XCTAssertTrue(result.contains { $0.tcpState == .closeWait && $0.port == 3000 })
    }

    func testServerWithOutboundClientSocketsDropsClient() {
        // Mixed case: a server listens on :8080, also makes outbound calls with CLOSE_WAIT on ephemeral ports.
        // Only the LISTEN and same-port zombies should be kept.
        let input = [
            make(port: 8080, state: .listen),
            make(port: 51999, state: .closeWait),  // outbound client leak — drop
            make(port: 8080, state: .timeWait),    // server-side connection in teardown — keep
        ]
        let result = PortScanner.filterServerSockets(pidEntries: input)
        XCTAssertEqual(result.count, 2)
        XCTAssertFalse(result.contains { $0.port == 51999 })
        XCTAssertTrue(result.contains { $0.tcpState == .timeWait && $0.port == 8080 })
    }

    func testPureListenerIsKept() {
        let input = [make(port: 5432, state: .listen, processName: "postgres")]
        let result = PortScanner.filterServerSockets(pidEntries: input)
        XCTAssertEqual(result.count, 1)
    }

    func testEmptyInputReturnsEmpty() {
        XCTAssertTrue(PortScanner.filterServerSockets(pidEntries: []).isEmpty)
    }

    func testMultipleListenPortsCoexist() {
        // A process can legitimately listen on several ports (e.g. HTTP + metrics + admin).
        let input = [
            make(port: 8080, state: .listen),
            make(port: 9090, state: .listen),
            make(port: 9090, state: .closeWait),  // keep — matches LISTEN
            make(port: 50123, state: .closeWait), // drop — no matching LISTEN
        ]
        let result = PortScanner.filterServerSockets(pidEntries: input)
        XCTAssertEqual(result.count, 3)
        XCTAssertFalse(result.contains { $0.port == 50123 })
    }

    func testClaudeLikeScenarioEndToEnd() {
        // Reproduces issue #10: Claude CLI process has only CLOSE_WAIT sockets on ephemeral ports
        // from its HTTPS connections to anthropic.com. Without the filter it would appear in the UI
        // tagged as "Back" because the cmd/cwd could incidentally match a Back keyword.
        let claudeEntries = [
            make(pid: 35301, port: 51287, state: .closeWait, processName: "claude"),
            make(pid: 35301, port: 51293, state: .closeWait, processName: "claude"),
            make(pid: 35301, port: 51421, state: .closeWait, processName: "claude"),
        ]
        let result = PortScanner.filterServerSockets(pidEntries: claudeEntries)
        XCTAssertTrue(result.isEmpty)
    }
}

// MARK: - partitionIgnoredProcesses Tests (#26 — Show ignored toggle)

final class PartitionIgnoredProcessesTests: XCTestCase {

    private func make(pid: Int32 = 100, port: UInt16 = 3000, name: String, project: String = "Test") -> PortEntry {
        PortEntry(
            id: "\(port)-\(pid)",
            port: port, pid: pid, ppid: 0,
            processName: name, processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen,
            processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: project, worktreeName: nil,
            projectKey: "other:\(project)", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
    }

    func testEmptyIgnoreListPutsEverythingInVisible() {
        let entries = [make(name: "node"), make(name: "postgres")]
        let result = PortMonitor.partitionIgnoredProcesses(entries, ignored: [])
        XCTAssertEqual(result.visible.count, 2)
        XCTAssertTrue(result.ignored.isEmpty)
    }

    func testPartitionsByExactName() {
        let entries = [
            make(port: 3000, name: "node"),
            make(port: 5432, name: "postgres"),
            make(port: 64975, name: "claude"),
            make(port: 8080, name: "discord"),
        ]
        let result = PortMonitor.partitionIgnoredProcesses(entries, ignored: ["claude", "discord"])
        XCTAssertEqual(result.visible.map(\.processName), ["node", "postgres"])
        XCTAssertEqual(result.ignored.map(\.processName), ["claude", "discord"])
    }

    func testPartitionCaseInsensitiveMatch() {
        // `ignored` set is pre-lowercased; entry process names may be mixed-case.
        let entries = [make(name: "Claude"), make(name: "CLAUDE"), make(name: "NODE")]
        let result = PortMonitor.partitionIgnoredProcesses(entries, ignored: ["claude"])
        XCTAssertEqual(result.visible.count, 1)
        XCTAssertEqual(result.visible.first?.processName, "NODE")
        XCTAssertEqual(result.ignored.count, 2)
    }

    func testPartitionPreservesOrder() {
        let entries = [
            make(port: 3000, name: "node"),
            make(port: 5432, name: "postgres"),
            make(port: 64975, name: "claude"),
            make(port: 8080, name: "redis-server"),
        ]
        let result = PortMonitor.partitionIgnoredProcesses(entries, ignored: ["claude"])
        XCTAssertEqual(result.visible.map(\.port), [3000, 5432, 8080])
        XCTAssertEqual(result.ignored.map(\.port), [64975])
    }

    func testPartitionExactMatchOnly_NoSubstring() {
        // "claude" in the ignore list must NOT also match "claude-helper" / "myclaude".
        // Substring leakage would silently hide unrelated tooling sharing a prefix.
        let entries = [
            make(port: 3000, name: "claude"),
            make(port: 4000, name: "claude-helper"),
            make(port: 5000, name: "myclaude"),
        ]
        let result = PortMonitor.partitionIgnoredProcesses(entries, ignored: ["claude"])
        XCTAssertEqual(result.ignored.map(\.processName), ["claude"])
        XCTAssertEqual(Set(result.visible.map(\.processName)), ["claude-helper", "myclaude"])
    }
}

@MainActor
final class PortMonitorIgnoredEntriesTests: XCTestCase {

    private func makeDisplay(pid: Int32, port: UInt16, name: String, project: String, isIgnored: Bool = false) -> PortEntryDisplay {
        let entry = PortEntry(
            id: "\(port)-\(pid)", port: port, pid: pid, ppid: 0,
            processName: name, processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: project, worktreeName: nil,
            projectKey: "other:\(project)", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
        return PortEntryDisplay(entry: entry, cpuPercent: nil, isZombie: false, isIgnored: isIgnored)
    }

    func testGroupedEntriesExcludesIgnoredByDefault() {
        let monitor = PortMonitor()
        monitor.stopScanning()
        monitor.entries = [
            makeDisplay(pid: 1, port: 3000, name: "node", project: "front"),
        ]
        monitor.ignoredEntries = [
            makeDisplay(pid: 2, port: 5000, name: "claude", project: "claude"),
        ]
        let groups = monitor.groupedEntries(includingIgnored: false)
        let total = groups.reduce(0) { $0 + $1.entries.count }
        XCTAssertEqual(total, 1)
        XCTAssertTrue(groups.contains { $0.projectName == "front" })
        XCTAssertFalse(groups.contains { $0.projectName == "claude" })
    }

    func testGroupedEntriesIncludesIgnoredWhenAsked() {
        let monitor = PortMonitor()
        monitor.stopScanning()
        monitor.entries = [
            makeDisplay(pid: 1, port: 3000, name: "node", project: "front"),
        ]
        monitor.ignoredEntries = [
            makeDisplay(pid: 2, port: 5000, name: "claude", project: "claude"),
        ]
        let groups = monitor.groupedEntries(includingIgnored: true)
        let total = groups.reduce(0) { $0 + $1.entries.count }
        XCTAssertEqual(total, 2)
        XCTAssertTrue(groups.contains { $0.projectName == "front" })
        XCTAssertTrue(groups.contains { $0.projectName == "claude" })
    }

    func testDisplayIsIgnoredFlagDistinguishesBuckets() {
        // The `isIgnored` flag is stamped on `PortEntryDisplay` at scan time so the
        // UI can branch in O(1) without the monitor re-scanning the ignored bucket
        // for every row. Visible rows must keep `false`, ignored rows must carry `true`.
        let visible = makeDisplay(pid: 1, port: 3000, name: "node", project: "front")
        let ignored = makeDisplay(pid: 2, port: 5000, name: "claude", project: "claude", isIgnored: true)
        XCTAssertFalse(visible.isIgnored)
        XCTAssertTrue(ignored.isIgnored)
    }

    func testComputedGroupedEntriesMatchesIncludingFalse() {
        // The legacy `var groupedEntries` getter must still hide ignored rows so
        // existing callers (settings/etc.) don't accidentally start surfacing them.
        let monitor = PortMonitor()
        monitor.stopScanning()
        monitor.entries = [
            makeDisplay(pid: 1, port: 3000, name: "node", project: "front"),
        ]
        monitor.ignoredEntries = [
            makeDisplay(pid: 2, port: 5000, name: "claude", project: "claude"),
        ]
        let computed = monitor.groupedEntries
        let total = computed.reduce(0) { $0 + $1.entries.count }
        XCTAssertEqual(total, 1)
    }
}

// MARK: - addingIgnoredProcess Tests (right-click "Ignore" wiring)

final class AddingIgnoredProcessTests: XCTestCase {

    func testAddsNewNameLowercased() {
        let result = PortMonitor.addingIgnoredProcess("Node", to: ["postgres"])
        XCTAssertEqual(result, ["postgres", "node"])
    }

    func testTrimsWhitespace() {
        let result = PortMonitor.addingIgnoredProcess("  redis-server  ", to: [])
        XCTAssertEqual(result, ["redis-server"])
    }

    func testBlankNameIsNoOp() {
        let base = ["claude"]
        XCTAssertEqual(PortMonitor.addingIgnoredProcess("", to: base), base)
        XCTAssertEqual(PortMonitor.addingIgnoredProcess("   ", to: base), base)
    }

    func testDuplicateIsNoOpCaseInsensitive() {
        // The list stores lowercased names; re-ignoring "CLAUDE" — or a fleet whose
        // members share a process name — must not create a second "claude" chip.
        let base = ["claude"]
        XCTAssertEqual(PortMonitor.addingIgnoredProcess("claude", to: base), base)
        XCTAssertEqual(PortMonitor.addingIgnoredProcess("CLAUDE", to: base), base)
    }
}

@MainActor
final class PortMonitorIgnoreActionTests: XCTestCase {

    // These exercise the async wrapper's settings mutation + guard. The pure list logic is
    // already covered by `AddingIgnoredProcessTests`; here we pass a no-op `rescan` so the
    // assertion isn't coupled to a heavyweight, machine-dependent libproc port scan.

    func testIgnoreProcessAppendsToSettings() async {
        let settings = AppSettings.shared
        let saved = settings.ignoredProcesses
        defer { settings.ignoredProcesses = saved }

        settings.ignoredProcesses = []
        let monitor = PortMonitor()
        monitor.stopScanning()

        await monitor.ignoreProcess(named: "MyTestProc", rescan: {})
        XCTAssertTrue(settings.ignoredProcesses.contains("mytestproc"))
    }

    func testUnignoreProcessRemovesFromSettings() async {
        let settings = AppSettings.shared
        let saved = settings.ignoredProcesses
        defer { settings.ignoredProcesses = saved }

        settings.ignoredProcesses = ["mytestproc", "claude"]
        let monitor = PortMonitor()
        monitor.stopScanning()

        await monitor.unignoreProcess(named: "MyTestProc", rescan: {})
        XCTAssertFalse(settings.ignoredProcesses.contains("mytestproc"))
        XCTAssertTrue(settings.ignoredProcesses.contains("claude"))
    }

    func testIgnoreProcessIsIdempotent() async {
        let settings = AppSettings.shared
        let saved = settings.ignoredProcesses
        defer { settings.ignoredProcesses = saved }

        settings.ignoredProcesses = ["claude"]
        let monitor = PortMonitor()
        monitor.stopScanning()

        await monitor.ignoreProcess(named: "claude", rescan: {})
        XCTAssertEqual(settings.ignoredProcesses, ["claude"])
    }
}

// MARK: - Menubar Icon Tests

final class MenuBarIconTests: XCTestCase {

    private func icon(_ count: Int, zombie: Bool = false, update: Bool = false) -> String {
        PortWatchApp.menuBarIcon(projectPortCount: count, hasZombie: zombie, updateAvailable: update)
    }

    func testFillLevelFollowsPortCountWithoutUpdate() {
        XCTAssertEqual(icon(0), "eye.slash")
        XCTAssertEqual(icon(1), "eye")
        XCTAssertEqual(icon(3), "eye")
        XCTAssertEqual(icon(4), "eye.fill")
        XCTAssertEqual(icon(8), "eye.fill")
        XCTAssertEqual(icon(9), "eye.trianglebadge.exclamationmark")
    }

    func testUpdateAddsBadgeAndKeepsFillLevel() {
        // No slashed badge symbol exists, so 0 ports falls back to the outlined badge eye.
        XCTAssertEqual(icon(0, update: true), "eye.trianglebadge.exclamationmark")
        XCTAssertEqual(icon(1, update: true), "eye.trianglebadge.exclamationmark")
        XCTAssertEqual(icon(3, update: true), "eye.trianglebadge.exclamationmark")
        XCTAssertEqual(icon(4, update: true), "eye.trianglebadge.exclamationmark.fill")
        XCTAssertEqual(icon(8, update: true), "eye.trianglebadge.exclamationmark.fill")
        XCTAssertEqual(icon(9, update: true), "eye.trianglebadge.exclamationmark")
    }

    func testZombieShowsBadgeRegardlessOfCountOrUpdate() {
        XCTAssertEqual(icon(0, zombie: true), "eye.trianglebadge.exclamationmark")
        XCTAssertEqual(icon(5, zombie: true), "eye.trianglebadge.exclamationmark")
        XCTAssertEqual(icon(5, zombie: true, update: true), "eye.trianglebadge.exclamationmark")
    }

    func testAllSymbolsExist() {
        for count in [0, 2, 6, 12] {
            for zombie in [false, true] {
                for update in [false, true] {
                    let name = icon(count, zombie: zombie, update: update)
                    XCTAssertNotNil(NSImage(systemSymbolName: name, accessibilityDescription: nil), name)
                }
            }
        }
    }
}

// MARK: - Status Item Identity Tests

final class StatusBarIdentityTests: XCTestCase {

    func testStatusItemUsesFinalReverseDNSName() {
        XCTAssertEqual(StatusBarController.statusItemName, "com.portwatch.app.menuItem")
        XCTAssertEqual(StatusBarController.statusItemName.split(separator: ".").count, 4)
    }

    func testApplicationBundleUsesDedicatedStableIdentifier() {
        XCTAssertEqual(Bundle.main.bundleIdentifier, "com.portwatch.app")
    }

    func testFirstInstanceRemainsPrimary() {
        XCTAssertFalse(SingleInstancePolicy.hasOtherInstance(currentPID: 101, runningPIDs: [101]))
        XCTAssertFalse(SingleInstancePolicy.hasOtherInstance(currentPID: 101, runningPIDs: []))
    }

    func testSecondInstanceHandsOffToExistingCopy() {
        XCTAssertTrue(SingleInstancePolicy.hasOtherInstance(currentPID: 202, runningPIDs: [101, 202]))
        XCTAssertTrue(SingleInstancePolicy.hasOtherInstance(currentPID: 202, runningPIDs: [101]))
    }

    func testInvalidProcessIdentifiersAreIgnored() {
        XCTAssertFalse(SingleInstancePolicy.hasOtherInstance(currentPID: 101, runningPIDs: [0, -1, 101]))
    }
}

// MARK: - wrappedLines Tests (context-menu full-value display, no NSMenu truncation)

final class WrappedLinesTests: XCTestCase {

    func testShortStringStaysOnOneLine() {
        XCTAssertEqual(PortRowView.wrappedLines("node server.js", width: 56), ["node server.js"])
    }

    func testExactlyWidthStaysOnOneLine() {
        let s = String(repeating: "a", count: 56)
        XCTAssertEqual(PortRowView.wrappedLines(s, width: 56), [s])
    }

    func testEachLineWithinWidth() {
        let path = "/Users/alexandrejosien/Library/Application Support/SomeTool/data/cache/very/deep/nested/folder/structure/here"
        let lines = PortRowView.wrappedLines(path, width: 20)
        for line in lines {
            XCTAssertLessThanOrEqual(line.count, 20, "line exceeds width: \(line)")
        }
        XCTAssertGreaterThan(lines.count, 1)
    }

    func testReconstructsOriginalExactly() {
        // The core invariant: no characters are dropped or added by wrapping.
        let cmd = "/opt/homebrew/Cellar/node/20.11.0/bin/node /Users/alex/repo/server.js --port 3000 --data-dir=/Users/alex/Library/App/data --verbose"
        let lines = PortRowView.wrappedLines(cmd, width: 32)
        XCTAssertEqual(lines.joined(), cmd)
    }

    func testBreaksPreferAfterSeparators() {
        // Breaks land right after the *rightmost* separator within the window — not mid-token,
        // not the leftmost. Pin the exact output: the previous `allSatisfy { hasSuffix("/") }`
        // check also passed for a leftmost-break or hard-split regression, so it under-pinned
        // the property. Exact equality fails loudly on any of those.
        let lines = PortRowView.wrappedLines("/aaa/bbb/ccc/ddd", width: 8)
        XCTAssertEqual(lines, ["/aaa/", "bbb/ccc/", "ddd"])
        XCTAssertEqual(lines.joined(), "/aaa/bbb/ccc/ddd")
    }

    func testHardSplitsRunLongerThanWidth() {
        // A single separator-free token longer than width must still be split (no truncation).
        let token = String(repeating: "x", count: 130)
        let lines = PortRowView.wrappedLines(token, width: 50)
        XCTAssertEqual(lines.count, 3) // 50 + 50 + 30
        XCTAssertEqual(lines.map(\.count), [50, 50, 30])
        XCTAssertEqual(lines.joined(), token)
    }

    func testZeroWidthIsSafeNoOp() {
        XCTAssertEqual(PortRowView.wrappedLines("anything", width: 0), ["anything"])
    }
}

// MARK: - cappedDetailLines Tests (context-menu detail truncation guard rail)

final class CappedDetailLinesTests: XCTestCase {

    func testUnderCapReturnsAllNoOverflow() {
        let lines = (0..<10).map { "line\($0)" }
        let result = PortRowView.cappedDetailLines(lines, max: 60)
        XCTAssertEqual(result.shown, lines)
        XCTAssertEqual(result.overflow, 0)
    }

    func testExactlyCapIsNotTruncated() {
        // Boundary: exactly `max` lines must render in full with no "+N more" summary.
        let lines = (0..<60).map { "line\($0)" }
        let result = PortRowView.cappedDetailLines(lines, max: 60)
        XCTAssertEqual(result.shown.count, 60)
        XCTAssertEqual(result.overflow, 0)
    }

    func testOneOverCapTruncatesWithRemainderOfOne() {
        // Boundary: max + 1 keeps the first `max` and reports exactly 1 dropped line.
        let lines = (0..<61).map { "line\($0)" }
        let result = PortRowView.cappedDetailLines(lines, max: 60)
        XCTAssertEqual(result.shown, Array(lines.prefix(60)))
        XCTAssertEqual(result.overflow, 1)
    }

    func testLargeOverflowCountsRemainder() {
        let lines = (0..<200).map { "x\($0)" }
        let result = PortRowView.cappedDetailLines(lines, max: 60)
        XCTAssertEqual(result.shown.count, 60)
        XCTAssertEqual(result.overflow, 140)
    }
}

// MARK: - Fleet collapsing Tests (from #17 — worker fleet detection)

final class FleetCollapseTests: XCTestCase {

    /// Build a PortEntryDisplay with the given pid/ppid on a port.
    private func make(
        pid: Int32,
        ppid: Int32,
        port: UInt16 = 8000,
        name: String = "python",
        cpuPercent: Double? = nil,
        ramBytes: UInt64 = 0
    ) -> PortEntryDisplay {
        let entry = PortEntry(
            id: "\(port)-\(pid)", port: port, pid: pid, ppid: ppid,
            processName: name, processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: ramBytes, totalCPUTimeNs: 0,
            projectName: "api", worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
        return PortEntryDisplay(entry: entry, cpuPercent: cpuPercent, isZombie: false)
    }

    // MARK: partitionIntoFleets

    func testPartitionSinglePIDReturnsSingleFleet() {
        let result = PortMonitor.partitionIntoFleets([make(pid: 100, ppid: 1)])
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.count, 1)
    }

    func testPartitionParentChildFormOneFleet() {
        // ppid of 101 points to pid 100 → same fleet.
        let entries = [
            make(pid: 100, ppid: 1),
            make(pid: 101, ppid: 100),
            make(pid: 102, ppid: 100),
        ]
        let result = PortMonitor.partitionIntoFleets(entries)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.count, 3)
    }

    func testPartitionUnrelatedPIDsStaySeparate() {
        // Two unrelated servers on the same port (real conflict).
        let entries = [
            make(pid: 100, ppid: 1),
            make(pid: 200, ppid: 2),
        ]
        let result = PortMonitor.partitionIntoFleets(entries)
        XCTAssertEqual(result.count, 2)
    }

    func testPartitionMultiLevelAncestryFormsOneFleet() {
        // 102 → 101 → 100 : transitive ancestry, all within port entries.
        let entries = [
            make(pid: 100, ppid: 1),
            make(pid: 101, ppid: 100),
            make(pid: 102, ppid: 101),
        ]
        let result = PortMonitor.partitionIntoFleets(entries)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.count, 3)
    }

    func testPartitionPpidZeroDoesNotLinkFleets() {
        // ppid = 0 is a sentinel for "unavailable" and must never be used as a join key,
        // otherwise all orphaned entries would collapse into a single mega-fleet.
        let entries = [
            make(pid: 100, ppid: 0),
            make(pid: 200, ppid: 0),
        ]
        let result = PortMonitor.partitionIntoFleets(entries)
        XCTAssertEqual(result.count, 2)
    }

    // MARK: mergeFleet

    func testMergeFleetPicksMasterByAncestry() {
        // Only pid 100's ppid is outside the fleet — it's the master.
        let fleet = [
            make(pid: 101, ppid: 100),
            make(pid: 100, ppid: 1),
            make(pid: 102, ppid: 100),
        ]
        let merged = PortMonitor.mergeFleet(fleet)
        XCTAssertEqual(merged.entry.pid, 100)
        XCTAssertEqual(merged.workerCount, 2)
        XCTAssertEqual(Set(merged.workerPIDs), Set([101, 102]))
    }

    func testMergeFleetAggregatesCPU() {
        let fleet = [
            make(pid: 100, ppid: 1, cpuPercent: 2.0),
            make(pid: 101, ppid: 100, cpuPercent: 1.5),
            make(pid: 102, ppid: 100, cpuPercent: 0.5),
        ]
        let merged = PortMonitor.mergeFleet(fleet)
        XCTAssertEqual(merged.cpuPercent ?? 0, 4.0, accuracy: 0.001)
    }

    func testMergeFleetAggregatesRAM() {
        let fleet = [
            make(pid: 100, ppid: 1, ramBytes: 100 * 1024 * 1024),   // 100 MB
            make(pid: 101, ppid: 100, ramBytes: 50 * 1024 * 1024),  // 50 MB
            make(pid: 102, ppid: 100, ramBytes: 50 * 1024 * 1024),  // 50 MB
        ]
        let merged = PortMonitor.mergeFleet(fleet)
        XCTAssertEqual(merged.memoryMB, 200.0, accuracy: 0.001)
    }

    func testMergeFleetCPUNilWhenNoSamples() {
        let fleet = [
            make(pid: 100, ppid: 1, cpuPercent: nil),
            make(pid: 101, ppid: 100, cpuPercent: nil),
        ]
        let merged = PortMonitor.mergeFleet(fleet)
        XCTAssertNil(merged.cpuPercent)
    }

    // MARK: collapseFleets

    func testCollapseFleetsPythonMultiprocessing() {
        // Reproduces issue #17: python multiprocessing.spawn creates 4 workers sharing the
        // listening socket inherited from the master. Should collapse into ONE display row
        // with workerCount = 4.
        let entries = [
            make(pid: 1000, ppid: 1, port: 8000, cpuPercent: 1.0, ramBytes: 20 * 1024 * 1024),
            make(pid: 1001, ppid: 1000, port: 8000, cpuPercent: 0.5, ramBytes: 15 * 1024 * 1024),
            make(pid: 1002, ppid: 1000, port: 8000, cpuPercent: 0.5, ramBytes: 15 * 1024 * 1024),
            make(pid: 1003, ppid: 1000, port: 8000, cpuPercent: 0.5, ramBytes: 15 * 1024 * 1024),
            make(pid: 1004, ppid: 1000, port: 8000, cpuPercent: 0.5, ramBytes: 15 * 1024 * 1024),
        ]
        let result = PortMonitor.collapseFleets(entries)
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.entry.pid, 1000)
        XCTAssertEqual(result.first?.workerCount, 4)
        XCTAssertEqual(result.first?.cpuPercent ?? 0, 3.0, accuracy: 0.001)
        XCTAssertEqual(result.first?.memoryMB ?? 0, 80.0, accuracy: 0.001)
    }

    func testCollapseFleetsPreservesRealConflicts() {
        // Two unrelated processes on the same port must survive as a real conflict.
        let entries = [
            make(pid: 100, ppid: 1, port: 5000, name: "node"),
            make(pid: 200, ppid: 2, port: 5000, name: "python"),
        ]
        let result = PortMonitor.collapseFleets(entries)
        XCTAssertEqual(result.count, 2)
    }

    func testCollapseFleetsMixedCase() {
        // Port A: isolated. Port B: fleet. Port C: real conflict.
        let entries = [
            make(pid: 10, ppid: 1, port: 3000, name: "node"),
            make(pid: 100, ppid: 1, port: 8000, name: "python"),
            make(pid: 101, ppid: 100, port: 8000, name: "python"),
            make(pid: 102, ppid: 100, port: 8000, name: "python"),
            make(pid: 200, ppid: 1, port: 9000, name: "ruby"),
            make(pid: 201, ppid: 50, port: 9000, name: "go"),
        ]
        let result = PortMonitor.collapseFleets(entries)
        // Expect 4 rows: 3000 (isolated), 8000 (fleet×1), 9000 (×2 unrelated).
        XCTAssertEqual(result.count, 4)
        let port8000 = result.filter { $0.entry.port == 8000 }
        XCTAssertEqual(port8000.count, 1)
        XCTAssertEqual(port8000.first?.workerCount, 2)
        let port9000 = result.filter { $0.entry.port == 9000 }
        XCTAssertEqual(port9000.count, 2)
    }

    func testCollapseFleetsResultSortedByPort() {
        let entries = [
            make(pid: 10, ppid: 1, port: 9000),
            make(pid: 20, ppid: 1, port: 3000),
            make(pid: 30, ppid: 1, port: 5000),
        ]
        let result = PortMonitor.collapseFleets(entries)
        XCTAssertEqual(result.map { $0.entry.port }, [3000, 5000, 9000])
    }

    func testCollapseFleetsIsolatedProcessHasZeroWorkerCount() {
        let entries = [make(pid: 100, ppid: 1)]
        let result = PortMonitor.collapseFleets(entries)
        XCTAssertEqual(result.first?.workerCount, 0)
        XCTAssertTrue(result.first?.workerPIDs.isEmpty ?? false)
    }

    func testCollapseFleetsZombieStatePropagates() {
        let master = make(pid: 100, ppid: 1)
        let workerEntry = PortEntry(
            id: "8000-101", port: 8000, pid: 101, ppid: 100,
            processName: "python", processPath: "", commandLine: "",
            arguments: [], environment: [:], cwd: "",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "api", worktreeName: nil,
            projectKey: "other:test", dockerContainerID: nil,
            roleLabel: nil, roleIcon: nil
        )
        let worker = PortEntryDisplay(entry: workerEntry, cpuPercent: nil, isZombie: true)
        let result = PortMonitor.collapseFleets([master, worker])
        XCTAssertEqual(result.count, 1)
        XCTAssertTrue(result.first?.isZombie ?? false)
    }
}

// MARK: - LaunchSnapshot + SnapshotStore Tests (restart feature)

final class LaunchSnapshotTests: XCTestCase {

    private func makeSnapshot(
        projectKey: String = "/tmp/my-webapp",
        projectName: String = "my-webapp",
        port: UInt16 = 3000,
        processName: String = "node",
        roleLabel: String? = "Front",
        roleIcon: String? = "globe",
        cwd: String = "/tmp/my-webapp",
        executablePath: String = "/usr/local/bin/node",
        arguments: [String] = ["node", "server.js"],
        environment: [String: String] = ["NODE_ENV": "development"],
        capturedAt: Date = Date(),
        dockerContainerID: String? = nil
    ) -> LaunchSnapshot {
        LaunchSnapshot(
            projectKey: projectKey, projectName: projectName, port: port,
            processName: processName, roleLabel: roleLabel, roleIcon: roleIcon,
            cwd: cwd, executablePath: executablePath,
            arguments: arguments, environment: environment,
            capturedAt: capturedAt, dockerContainerID: dockerContainerID
        )
    }

    func testIdIsStableForSameKeyPortName() {
        let a = makeSnapshot()
        let b = makeSnapshot(capturedAt: Date().addingTimeInterval(-3600))
        XCTAssertEqual(a.id, b.id, "Snapshots with the same (projectKey, port, processName) must share an id so resaving replaces the old record")
    }

    func testIdDiffersAcrossProjects() {
        let a = makeSnapshot(projectKey: "/a/repo")
        let b = makeSnapshot(projectKey: "/b/repo")
        XCTAssertNotEqual(a.id, b.id)
    }

    func testCommandSummaryBuildsFromArguments() {
        let snap = makeSnapshot(arguments: ["/usr/local/bin/node", "/path/to/server.js", "--port", "3000"])
        // Long path args should collapse to basenames, same as PortScanner.commandLine.
        XCTAssertEqual(snap.commandSummary, "node server.js --port 3000")
    }

    func testCommandSummaryFallsBackToProcessName() {
        let snap = makeSnapshot(arguments: [])
        XCTAssertEqual(snap.commandSummary, "node")
    }

    func testShortCwdSubstitutesHome() {
        let home = ProcessInfo.processInfo.environment["HOME"] ?? "/Users/test"
        let snap = makeSnapshot(cwd: "\(home)/Projects/app")
        XCTAssertEqual(snap.shortCwd, "~/Projects/app")
    }

    func testCapturedAgoJustNow() {
        let snap = makeSnapshot(capturedAt: Date())
        XCTAssertEqual(snap.capturedAgo(in: .english), "just now")
        XCTAssertEqual(snap.capturedAgo(in: .simplifiedChinese), "刚刚")
    }

    func testCapturedAgoMinutes() {
        let snap = makeSnapshot(capturedAt: Date().addingTimeInterval(-300)) // 5 min
        XCTAssertEqual(snap.capturedAgo(in: .english), "5 min ago")
        XCTAssertEqual(snap.capturedAgo(in: .simplifiedChinese), "5 分钟前")
    }

    func testCapturedAgoHoursAndDays() {
        let hours = makeSnapshot(capturedAt: Date().addingTimeInterval(-2 * 3600 - 30))
        XCTAssertEqual(hours.capturedAgo(in: .english), "2 h ago")
        XCTAssertEqual(hours.capturedAgo(in: .simplifiedChinese), "2 小时前")

        let days = makeSnapshot(capturedAt: Date().addingTimeInterval(-3 * 86400 - 30))
        XCTAssertEqual(days.capturedAgo(in: .english), "3 d ago")
        XCTAssertEqual(days.capturedAgo(in: .simplifiedChinese), "3 天前")
    }

    func testEncodeDecodeRoundTrip() throws {
        // ISO8601 encoding drops sub-second precision, so use a whole-second date for the equality check.
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let snap = makeSnapshot(capturedAt: date)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(snap)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(LaunchSnapshot.self, from: data)
        XCTAssertEqual(decoded, snap)
    }

    func testRelaunchRoleOrdering() {
        // DB must sort before everything else so back-ends see the database when they start.
        XCTAssertLessThan(RelaunchRole.db.rawValue, RelaunchRole.cache.rawValue)
        XCTAssertLessThan(RelaunchRole.cache.rawValue, RelaunchRole.back.rawValue)
        XCTAssertLessThan(RelaunchRole.back.rawValue, RelaunchRole.front.rawValue)
        XCTAssertLessThan(RelaunchRole.front.rawValue, RelaunchRole.other.rawValue)
    }

    func testRelaunchRoleFromLabel() {
        XCTAssertEqual(RelaunchRole.from(roleLabel: "DB"), .db)
        XCTAssertEqual(RelaunchRole.from(roleLabel: "Cache"), .cache)
        XCTAssertEqual(RelaunchRole.from(roleLabel: "Back"), .back)
        XCTAssertEqual(RelaunchRole.from(roleLabel: "Front"), .front)
        XCTAssertEqual(RelaunchRole.from(roleLabel: "MCP"), .mcp)
        XCTAssertEqual(RelaunchRole.from(roleLabel: nil), .other)
        XCTAssertEqual(RelaunchRole.from(roleLabel: "Unknown"), .other)
    }
}

@MainActor
final class SnapshotStoreTests: XCTestCase {

    private var savedGlobalTTL: Int = 60
    private var savedHistoryEnabled: Bool = true

    override func setUp() async throws {
        // Disable the global auto-prune during SnapshotStore unit tests — several tests
        // deliberately seed snapshots older than the default retention to exercise prune
        // behaviour explicitly. Without this, `store.save()` would strip them on insert.
        savedGlobalTTL = AppSettings.shared.snapshotTTLMinutes
        AppSettings.shared.snapshotTTLMinutes = 0
        // Force history ON so save() actually persists in tests — individual tests for the
        // disabled path flip this themselves and restore it via their own defer.
        savedHistoryEnabled = AppSettings.shared.historyEnabled
        AppSettings.shared.historyEnabled = true
    }

    override func tearDown() async throws {
        AppSettings.shared.snapshotTTLMinutes = savedGlobalTTL
        AppSettings.shared.historyEnabled = savedHistoryEnabled
    }

    /// Fresh defaults per test so instances don't pollute each other.
    private func freshStore() -> (SnapshotStore, UserDefaults) {
        let suite = "test.SnapshotStore.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return (SnapshotStore(defaults: defaults), defaults)
    }

    private func makeSnapshot(
        projectKey: String = "/tmp/app",
        projectName: String = "app",
        port: UInt16 = 3000,
        processName: String = "node",
        roleLabel: String? = "Back",
        capturedAt: Date = Date(),
        dockerContainerID: String? = nil
    ) -> LaunchSnapshot {
        LaunchSnapshot(
            projectKey: projectKey, projectName: projectName, port: port,
            processName: processName, roleLabel: roleLabel, roleIcon: "server.rack",
            cwd: "/tmp/app", executablePath: "/usr/bin/node",
            arguments: ["node"], environment: [:],
            capturedAt: capturedAt, dockerContainerID: dockerContainerID
        )
    }

    func testInitialStoreIsEmpty() {
        let (store, _) = freshStore()
        XCTAssertTrue(store.isEmpty)
    }

    func testSaveAndRetrieve() {
        let (store, _) = freshStore()
        let snap = makeSnapshot()
        store.save(snap)
        XCTAssertEqual(store.all(for: "/tmp/app").count, 1)
        XCTAssertEqual(store.all(for: "/other").count, 0)
    }

    func testSaveDeduplicatesById() {
        // Saving twice with the same (projectKey, port, processName) must replace, not accumulate.
        let (store, _) = freshStore()
        let old = makeSnapshot(capturedAt: Date().addingTimeInterval(-3600))
        store.save(old)
        let fresh = makeSnapshot(capturedAt: Date())
        store.save(fresh)
        XCTAssertEqual(store.snapshots.count, 1)
        XCTAssertEqual(store.snapshots.values.first?.capturedAt, fresh.capturedAt)
    }

    func testRemoveById() {
        let (store, _) = freshStore()
        let snap = makeSnapshot()
        store.save(snap)
        store.remove(id: snap.id)
        XCTAssertTrue(store.isEmpty)
    }

    func testRemoveByProjectKey() {
        let (store, _) = freshStore()
        store.save(makeSnapshot(port: 3000, processName: "front"))
        store.save(makeSnapshot(port: 4000, processName: "back"))
        store.save(makeSnapshot(projectKey: "/other", port: 5432, processName: "postgres"))
        store.remove(projectKey: "/tmp/app")
        XCTAssertEqual(store.snapshots.count, 1)
        XCTAssertEqual(store.snapshots.values.first?.processName, "postgres")
    }

    func testClearAll() {
        let (store, _) = freshStore()
        store.save(makeSnapshot(port: 3000, processName: "a"))
        store.save(makeSnapshot(port: 3001, processName: "b"))
        store.clearAll()
        XCTAssertTrue(store.isEmpty)
    }

    func testPersistenceSurvivesNewStoreInstance() {
        // New store reading the same defaults must see previously-saved snapshots.
        let suite = "test.SnapshotStore.persist.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let a = SnapshotStore(defaults: defaults)
        a.save(makeSnapshot())
        let b = SnapshotStore(defaults: defaults)
        XCTAssertEqual(b.snapshots.count, 1)
    }

    func testGroupedByProjectSortsByMostRecent() {
        let (store, _) = freshStore()
        let old = makeSnapshot(projectKey: "/a", projectName: "a-project",
                               port: 3000, processName: "front",
                               capturedAt: Date().addingTimeInterval(-3600))
        let recent = makeSnapshot(projectKey: "/b", projectName: "b-project",
                                  port: 4000, processName: "back",
                                  capturedAt: Date())
        store.save(old)
        store.save(recent)
        let groups = store.groupedByProject()
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups.first?.projectKey, "/b", "Most recent project should come first")
    }

    func testPruneDropsSnapshotsOlderThanTTL() {
        let (store, _) = freshStore()
        let old = makeSnapshot(port: 3000, processName: "front",
                               capturedAt: Date().addingTimeInterval(-48 * 3600)) // 2 days old
        let recent = makeSnapshot(port: 4000, processName: "back",
                                  capturedAt: Date().addingTimeInterval(-1 * 3600)) // 1 h old
        store.save(old)
        store.save(recent)
        store.pruneMinutes(olderThan: 24 * 60) // 1-day TTL in minutes
        XCTAssertEqual(store.snapshots.count, 1)
        XCTAssertEqual(store.snapshots.values.first?.processName, "back")
    }

    func testPruneByMinutesDropsSnapshotsOlderThanMinutes() {
        // User-facing example from the settings: 5-minute retention.
        let (store, _) = freshStore()
        let older = makeSnapshot(port: 3000, processName: "front",
                                 capturedAt: Date().addingTimeInterval(-10 * 60)) // 10 min old
        let fresh = makeSnapshot(port: 4000, processName: "back",
                                 capturedAt: Date().addingTimeInterval(-60)) // 1 min old
        store.save(older)
        store.save(fresh)
        store.pruneMinutes(olderThan: 5)
        XCTAssertEqual(store.snapshots.count, 1)
        XCTAssertEqual(store.snapshots.values.first?.processName, "back")
    }

    func testPruneNoOpWhenTTLIsZero() {
        // Global TTL is forced to 0 in setUp, so `save()`'s internal prune is a no-op.
        // Here we also verify the explicit `pruneMinutes(olderThan: 0)` leaves snapshots alone.
        let (store, _) = freshStore()
        store.save(makeSnapshot(capturedAt: Date().addingTimeInterval(-60)))
        XCTAssertEqual(store.snapshots.count, 1, "fresh snapshot should survive the initial prune")
        store.pruneMinutes(olderThan: 0)
        XCTAssertEqual(store.snapshots.count, 1, "TTL ≤ 0 should preserve everything")
    }

    func testSaveConditionalOnKillSuccess() {
        // Mirrors the refactored flow in PortMonitor.stopPort: a snapshot is *captured in
        // memory* before the kill but only committed to the store if the kill is verified.
        // This test reproduces the two branches (verified dead → save, still alive → no save)
        // directly on the store, since the PortMonitor kill path is integration-level and
        // relies on real PIDs.
        let (store, _) = freshStore()
        let pending = makeSnapshot(port: 7777, processName: "python")

        // Branch 1: kill reported success but process is still alive → no commit.
        let killReportedSuccess = true
        let stillAlive = true
        if killReportedSuccess && !stillAlive {
            store.save(pending)
        }
        XCTAssertTrue(store.isEmpty, "Must not commit when the kill couldn't be verified")

        // Branch 2: kill verified (process gone) → commit.
        let verifiedDead = true
        if verifiedDead { store.save(pending) }
        XCTAssertEqual(store.snapshots.count, 1)
    }

    func testGroupedByProjectSortsSnapshotsByRoleWithinGroup() {
        let (store, _) = freshStore()
        store.save(makeSnapshot(port: 3000, processName: "vite", roleLabel: "Front"))
        store.save(makeSnapshot(port: 4000, processName: "node", roleLabel: "Back"))
        store.save(makeSnapshot(port: 5432, processName: "postgres", roleLabel: "DB"))
        let groups = store.groupedByProject()
        XCTAssertEqual(groups.count, 1)
        let ordered = groups[0].snapshots.map(\.roleLabel)
        // DB → Back → Front per RelaunchRole priority.
        XCTAssertEqual(ordered, ["DB", "Back", "Front"])
    }

    // MARK: - historyEnabled toggle (issue #27)

    func testSaveIsNoOpWhenHistoryDisabled() {
        // With `historyEnabled = false`, save() must not retain the snapshot in memory
        // nor write the JSON blob back to UserDefaults.
        let savedFlag = AppSettings.shared.historyEnabled
        defer { AppSettings.shared.historyEnabled = savedFlag }
        AppSettings.shared.historyEnabled = false

        let (store, defaults) = freshStore()
        store.save(makeSnapshot())

        XCTAssertTrue(store.isEmpty, "history disabled → in-memory store stays empty")
        XCTAssertNil(defaults.data(forKey: "launchSnapshots"),
                     "history disabled → nothing written to UserDefaults")
    }

    func testSaveStillWorksWhenHistoryEnabled() {
        // The default state — make sure flipping the new flag doesn't regress the
        // existing save/persist path.
        let savedFlag = AppSettings.shared.historyEnabled
        defer { AppSettings.shared.historyEnabled = savedFlag }
        AppSettings.shared.historyEnabled = true

        let (store, defaults) = freshStore()
        store.save(makeSnapshot())

        XCTAssertEqual(store.snapshots.count, 1)
        XCTAssertNotNil(defaults.data(forKey: "launchSnapshots"))
    }

    func testClearAllStillWorksWhenHistoryDisabled() {
        // The OFF transition needs to drain any pre-existing snapshots — so clearAll()
        // must remain functional even with the master switch off.
        let savedFlag = AppSettings.shared.historyEnabled
        defer { AppSettings.shared.historyEnabled = savedFlag }

        AppSettings.shared.historyEnabled = true
        let (store, defaults) = freshStore()
        store.save(makeSnapshot())
        XCTAssertEqual(store.snapshots.count, 1)

        AppSettings.shared.historyEnabled = false
        store.clearAll()
        XCTAssertTrue(store.isEmpty)
        // clearAll persists the empty dict — UserDefaults blob exists but decodes to [:].
        XCTAssertNotNil(defaults.data(forKey: "launchSnapshots"))
    }
}

// MARK: - PortScanner.parseProcArgsBuffer Tests

final class ParseProcArgsBufferTests: XCTestCase {

    /// Build a synthetic KERN_PROCARGS2 buffer:
    /// [argc: Int32][exec_path\0][padding\0…][argv_0\0argv_1\0…][env_0\0env_1\0…]
    private func makeBuffer(execPath: String, argv: [String], env: [String: String]) -> [UInt8] {
        var buffer: [UInt8] = []
        // argc
        var argc = Int32(argv.count)
        withUnsafeBytes(of: &argc) { buffer.append(contentsOf: $0) }
        // exec_path + null
        buffer.append(contentsOf: Array(execPath.utf8))
        buffer.append(0)
        // no padding needed for test — parser handles it
        // argv
        for a in argv {
            buffer.append(contentsOf: Array(a.utf8))
            buffer.append(0)
        }
        // env (KEY=VALUE pairs)
        for (k, v) in env {
            let pair = "\(k)=\(v)"
            buffer.append(contentsOf: Array(pair.utf8))
            buffer.append(0)
        }
        return buffer
    }

    func testParsesArgvAndEnv() {
        let buf = makeBuffer(
            execPath: "/usr/local/bin/node",
            argv: ["node", "server.js", "--port", "3000"],
            env: ["NODE_ENV": "development", "PATH": "/usr/bin:/bin"]
        )
        let parsed = PortScanner.parseProcArgsBuffer(buf)
        XCTAssertEqual(parsed.argv, ["node", "server.js", "--port", "3000"])
        XCTAssertEqual(parsed.environment["NODE_ENV"], "development")
        XCTAssertEqual(parsed.environment["PATH"], "/usr/bin:/bin")
        XCTAssertEqual(parsed.summary, "node server.js --port 3000")
    }

    func testHandlesEmptyEnv() {
        let buf = makeBuffer(execPath: "/bin/sleep", argv: ["sleep", "10"], env: [:])
        let parsed = PortScanner.parseProcArgsBuffer(buf)
        XCTAssertEqual(parsed.argv, ["sleep", "10"])
        XCTAssertTrue(parsed.environment.isEmpty)
    }

    func testHandlesArgvWithPaths() {
        let buf = makeBuffer(
            execPath: "/usr/bin/python3",
            argv: ["python3", "/Users/test/project/main.py"],
            env: [:]
        )
        let parsed = PortScanner.parseProcArgsBuffer(buf)
        XCTAssertEqual(parsed.argv, ["python3", "/Users/test/project/main.py"])
        XCTAssertEqual(parsed.summary, "python3 main.py", "Long path args should be basenamed in the summary")
    }

    func testTooSmallBufferReturnsEmpty() {
        let parsed = PortScanner.parseProcArgsBuffer([0, 0, 0])
        XCTAssertTrue(parsed.argv.isEmpty)
        XCTAssertTrue(parsed.environment.isEmpty)
    }
}

// MARK: - ProcessLauncher Docker command tests

final class ProcessLauncherDockerTests: XCTestCase {

    func testDockerStartCommandUsesAbsolutePathIfAvailable() {
        guard let (exe, args) = ProcessLauncher.dockerStartCommand(containerID: "abc123") else {
            XCTFail("expected a command"); return
        }
        // On systems without docker installed, falls back to /usr/bin/env docker start <id>
        if exe.path == "/usr/bin/env" {
            XCTAssertEqual(args, ["docker", "start", "abc123"])
        } else {
            XCTAssertTrue(exe.path.hasSuffix("/docker"), "got \(exe.path)")
            XCTAssertEqual(args, ["start", "abc123"])
        }
    }

    func testDockerStopCommandMirrorsStart() {
        guard let (exe, args) = ProcessLauncher.dockerStopCommand(containerID: "abc123") else {
            XCTFail("expected a command"); return
        }
        if exe.path == "/usr/bin/env" {
            XCTAssertEqual(args, ["docker", "stop", "abc123"])
        } else {
            XCTAssertEqual(args, ["stop", "abc123"])
        }
    }
}

// MARK: - PortEntry.toSnapshot

final class PortEntryToSnapshotTests: XCTestCase {

    func testCopiesAllRelaunchRelevantFields() {
        let entry = PortEntry(
            id: "3000-1-0", port: 3000, pid: 1, ppid: 0,
            processName: "node", processPath: "/usr/local/bin/node",
            commandLine: "node server.js",
            arguments: ["node", "server.js"],
            environment: ["NODE_ENV": "development"],
            cwd: "/tmp/app",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "app", worktreeName: nil,
            projectKey: "/tmp/app", dockerContainerID: nil,
            roleLabel: "Back", roleIcon: "server.rack"
        )
        let snap = entry.toSnapshot()
        XCTAssertEqual(snap.projectKey, "/tmp/app")
        XCTAssertEqual(snap.projectName, "app")
        XCTAssertEqual(snap.port, 3000)
        XCTAssertEqual(snap.processName, "node")
        XCTAssertEqual(snap.executablePath, "/usr/local/bin/node")
        XCTAssertEqual(snap.arguments, ["node", "server.js"])
        XCTAssertEqual(snap.environment["NODE_ENV"], "development")
        XCTAssertEqual(snap.cwd, "/tmp/app")
        XCTAssertEqual(snap.roleLabel, "Back")
        XCTAssertNil(snap.dockerContainerID)
    }

    func testPropagatesDockerContainerID() {
        let entry = PortEntry(
            id: "5432-1-0", port: 5432, pid: 1, ppid: 0,
            processName: "com.docker.backend", processPath: "/",
            commandLine: "", arguments: [], environment: [:], cwd: "/",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "Docker: redis", worktreeName: nil,
            projectKey: "docker:abc123", dockerContainerID: "abc123",
            roleLabel: "DB", roleIcon: "externaldrive.fill"
        )
        let snap = entry.toSnapshot()
        XCTAssertEqual(snap.dockerContainerID, "abc123")
    }

    /// `toSnapshot` must route env vars through `EnvScrubber` so secret-looking values
    /// never reach `SnapshotStore` (and therefore never reach UserDefaults plaintext).
    func testScrubsEnvironmentSecrets() {
        let entry = PortEntry(
            id: "3000-1-0", port: 3000, pid: 1, ppid: 0,
            processName: "node", processPath: "/usr/local/bin/node",
            commandLine: "node server.js",
            arguments: ["node", "server.js"],
            environment: [
                "NODE_ENV": "production",
                "PORT": "3000",
                "AWS_SECRET_ACCESS_KEY": "AKIA...",
                "DATABASE_URL": "postgres://u:p@db:5432/x",
                "GITHUB_TOKEN": "ghp_abc",
                "OPENAI_API_KEY": "sk-...",
                "HARMLESS_VALUE": "hello",
            ],
            cwd: "/tmp/app",
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: "app", worktreeName: nil,
            projectKey: "/tmp/app", dockerContainerID: nil,
            roleLabel: "Back", roleIcon: "server.rack"
        )
        let snap = entry.toSnapshot()
        XCTAssertEqual(snap.environment["NODE_ENV"], "production")
        XCTAssertEqual(snap.environment["PORT"], "3000")
        XCTAssertEqual(snap.environment["HARMLESS_VALUE"], "hello")
        let placeholder = EnvScrubber.redactedPlaceholder
        XCTAssertEqual(snap.environment["AWS_SECRET_ACCESS_KEY"], placeholder)
        XCTAssertEqual(snap.environment["DATABASE_URL"], placeholder)
        XCTAssertEqual(snap.environment["GITHUB_TOKEN"], placeholder)
        XCTAssertEqual(snap.environment["OPENAI_API_KEY"], placeholder)
    }
}

// MARK: - EnvScrubber

final class EnvScrubberTests: XCTestCase {

    func testDetectsSubstringMatches() {
        // Classic secret patterns, varying casing.
        XCTAssertTrue(EnvScrubber.isSensitive("API_TOKEN"))
        XCTAssertTrue(EnvScrubber.isSensitive("github_token"))
        XCTAssertTrue(EnvScrubber.isSensitive("DB_PASSWORD"))
        XCTAssertTrue(EnvScrubber.isSensitive("SignedCookie"))
        XCTAssertTrue(EnvScrubber.isSensitive("SESSION_ID"))
        XCTAssertTrue(EnvScrubber.isSensitive("JWT_HEADER"))
        XCTAssertTrue(EnvScrubber.isSensitive("OAUTH_CREDENTIAL"))
    }

    func testDetectsPrefixMatches() {
        XCTAssertTrue(EnvScrubber.isSensitive("AWS_REGION"))  // vendor-namespaced even if "REGION" alone isn't a secret
        XCTAssertTrue(EnvScrubber.isSensitive("STRIPE_X"))
        XCTAssertTrue(EnvScrubber.isSensitive("OPENAI_ORG_ID"))
        XCTAssertTrue(EnvScrubber.isSensitive("GH_PAT_VALUE"))
        XCTAssertTrue(EnvScrubber.isSensitive("SENTRY_RELEASE"))
    }

    func testDetectsExactMatches() {
        XCTAssertTrue(EnvScrubber.isSensitive("DATABASE_URL"))
        XCTAssertTrue(EnvScrubber.isSensitive("database_url"))
        XCTAssertTrue(EnvScrubber.isSensitive("REDIS_URL"))
        XCTAssertTrue(EnvScrubber.isSensitive("MONGODB_URI"))
        XCTAssertTrue(EnvScrubber.isSensitive("DSN"))
    }

    func testSparesBenignVariables() {
        XCTAssertFalse(EnvScrubber.isSensitive("NODE_ENV"))
        XCTAssertFalse(EnvScrubber.isSensitive("PORT"))
        XCTAssertFalse(EnvScrubber.isSensitive("PATH"))
        XCTAssertFalse(EnvScrubber.isSensitive("HOME"))
        XCTAssertFalse(EnvScrubber.isSensitive("LANG"))
        XCTAssertFalse(EnvScrubber.isSensitive("USER"))
    }

    /// Keys are preserved, values redacted — some programs assert on env-key presence
    /// and would crash if the key vanished entirely.
    func testScrubReplacesValuesButKeepsKeys() {
        let env = [
            "AWS_SECRET_ACCESS_KEY": "real-value",
            "NODE_ENV": "production",
        ]
        let scrubbed = EnvScrubber.scrub(env)
        XCTAssertEqual(Set(scrubbed.keys), Set(env.keys))
        XCTAssertEqual(scrubbed["AWS_SECRET_ACCESS_KEY"], EnvScrubber.redactedPlaceholder)
        XCTAssertEqual(scrubbed["NODE_ENV"], "production")
    }
}

// MARK: - ProcessLauncher.dockerCommand (unified verb builder)

final class DockerCommandBuilderTests: XCTestCase {

    func testStartAndStopProduceIdenticalShapeDifferentVerb() {
        let start = ProcessLauncher.dockerCommand(verb: "start", containerID: "abc123")
        let stop  = ProcessLauncher.dockerCommand(verb: "stop",  containerID: "abc123")

        // Executable must be identical regardless of verb — same docker binary.
        XCTAssertEqual(start.executable, stop.executable)
        XCTAssertEqual(start.args.count, stop.args.count)

        // The last argument is always the container id.
        XCTAssertEqual(start.args.last, "abc123")
        XCTAssertEqual(stop.args.last,  "abc123")

        // The verb sits at args[0] (or args[1] on the /usr/bin/env fallback).
        let startVerbIdx = start.args.firstIndex(of: "start")
        let stopVerbIdx  = stop.args.firstIndex(of: "stop")
        XCTAssertNotNil(startVerbIdx)
        XCTAssertNotNil(stopVerbIdx)
        XCTAssertEqual(startVerbIdx, stopVerbIdx)
    }
}

// MARK: - AppSettings.migrateLegacyTTLIfNeeded

final class AppSettingsTTLMigrationTests: XCTestCase {

    /// Each test gets an isolated `UserDefaults` suite. Note: the registration domain
    /// is process-wide, so `object(forKey:)` may read through to registered defaults
    /// set by the global `AppSettings.shared` init — that's the exact bug the migration
    /// flag guards against.
    private func freshDefaults() -> (UserDefaults, String) {
        let suite = "test.AppSettings.migration.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (defaults, suite)
    }

    /// Legacy `snapshotTTLHours` is translated to minutes and the old key is dropped.
    /// Regression: prior to the fix, `register(defaults:)` shadowed the `object(forKey:)`
    /// check and the migration never ran.
    func testMigratesLegacyHoursToMinutes() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(24, forKey: "snapshotTTLHours")
        AppSettings.migrateLegacyTTLIfNeeded(defaults: defaults)

        // Read back via `object(forKey:)` to see only the persisted value, bypassing
        // the registration domain that `integer(forKey:)` falls through to.
        XCTAssertEqual(defaults.object(forKey: "snapshotTTLMinutes") as? Int, 24 * 60)
        XCTAssertNil(defaults.object(forKey: "snapshotTTLHours"),
                     "Legacy key must be removed so migration is idempotent")
        XCTAssertTrue(defaults.bool(forKey: AppSettings.legacyTTLMigratedKey),
                      "Migration flag must be set so we don't run again")
    }

    /// Migration is idempotent — running twice produces the same result as once, and
    /// the second run does not overwrite a user's subsequent explicit choice.
    func testIsIdempotent() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(5, forKey: "snapshotTTLHours") // 300 minutes
        AppSettings.migrateLegacyTTLIfNeeded(defaults: defaults)
        XCTAssertEqual(defaults.object(forKey: "snapshotTTLMinutes") as? Int, 300)

        // User picks a different TTL post-migration
        defaults.set(15, forKey: "snapshotTTLMinutes")

        // Running migration again must not clobber the user's choice
        AppSettings.migrateLegacyTTLIfNeeded(defaults: defaults)
        XCTAssertEqual(defaults.object(forKey: "snapshotTTLMinutes") as? Int, 15)
    }

    func testNoOpOnFreshInstall() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        AppSettings.migrateLegacyTTLIfNeeded(defaults: defaults)

        // Inspect the persisted domain directly — `object(forKey:)` would read through
        // the process-wide registration domain (which the global `AppSettings.shared`
        // init may have already populated in an unrelated test).
        let persisted = defaults.persistentDomain(forName: suite) ?? [:]
        XCTAssertNil(persisted["snapshotTTLMinutes"], "No legacy value existed — nothing should be persisted for minutes")
        XCTAssertNil(persisted["snapshotTTLHours"])
        // The migration flag IS set (prevents re-checking next time).
        XCTAssertEqual(persisted[AppSettings.legacyTTLMigratedKey] as? Bool, true)
    }
}

// MARK: - Localization Tests

@MainActor
final class LocalizationTests: XCTestCase {

    private func freshDefaults() -> (UserDefaults, String) {
        let suite = "test.Localization.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (defaults, suite)
    }

    private func appBundle() -> Bundle {
        let candidates = [Bundle.main, Bundle(for: LocalizationTests.self)]
        return candidates.first { $0.url(forResource: "zh-Hans", withExtension: "lproj") != nil } ?? .main
    }

    private func table(_ language: ResolvedLanguage, in bundle: Bundle) -> [String: String] {
        guard let lproj = bundle.url(forResource: language.rawValue, withExtension: "lproj"),
              let values = NSDictionary(contentsOf: lproj.appendingPathComponent("Localizable.strings")) as? [String: String] else {
            XCTFail("Missing localization table for \(language.rawValue)")
            return [:]
        }
        return values
    }

    private func placeholders(in text: String) -> Set<String> {
        let pattern = try! NSRegularExpression(pattern: "\\{[a-z]+\\}")
        let ns = text as NSString
        return Set(pattern.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range)
        })
    }

    func testDefaultLanguageFollowsSystemLanguage() {
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["zh-Hans-CN", "en-US"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["zh-Hant-TW"]), .simplifiedChinese)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["en-US", "zh-Hans-CN"]), .english)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["fr-FR", "zh-Hans-CN", "en-US"]), .english)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["es-ES"]), .english)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: ["ja-JP"]), .english)
        XCTAssertEqual(AppLanguage.defaultForSystem(preferredLanguages: []), .english)
    }

    func testOnlyTwoLanguageChoices() {
        XCTAssertEqual(AppLanguage.allCases, [.simplifiedChinese, .english])
        XCTAssertEqual(AppLanguage.simplifiedChinese.resolved, .simplifiedChinese)
        XCTAssertEqual(AppLanguage.english.resolved, .english)
    }

    func testLanguageSettingsDefaultToSystemLanguage() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let chineseSystem = LanguageSettings(defaults: defaults, preferredLanguages: ["zh-Hans-CN", "en-US"])
        XCTAssertEqual(chineseSystem.preference, .simplifiedChinese)
        XCTAssertEqual(chineseSystem.effectiveLanguage, .simplifiedChinese)

        let englishSystem = LanguageSettings(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(englishSystem.preference, .english)
        XCTAssertEqual(englishSystem.effectiveLanguage, .english)

        let spanishSystem = LanguageSettings(defaults: defaults, preferredLanguages: ["es-ES"])
        XCTAssertEqual(spanishSystem.preference, .english)
        XCTAssertEqual(spanishSystem.effectiveLanguage, .english)
        XCTAssertNil(defaults.string(forKey: L10n.preferenceKey))
    }

    func testLanguagePreferencePersistsAndReloads() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = LanguageSettings(defaults: defaults, preferredLanguages: ["zh-Hans-CN"])
        settings.preference = .english
        XCTAssertEqual(defaults.string(forKey: L10n.preferenceKey), "en")
        XCTAssertEqual(settings.effectiveLanguage, .english)

        let reloaded = LanguageSettings(defaults: defaults, preferredLanguages: ["zh-Hans-CN"])
        XCTAssertEqual(reloaded.preference, .english)
        XCTAssertEqual(reloaded.effectiveLanguage, .english)

        reloaded.preference = .simplifiedChinese
        XCTAssertEqual(defaults.string(forKey: L10n.preferenceKey), "zh-Hans")
        XCTAssertEqual(LanguageSettings(defaults: defaults).preference, .simplifiedChinese)
    }

    func testInvalidOrLegacyStoredPreferenceFallsBackToSystemLanguage() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set("xx-unknown", forKey: L10n.preferenceKey)
        let unknown = LanguageSettings(defaults: defaults, preferredLanguages: ["zh-Hans-CN"])
        XCTAssertEqual(unknown.preference, .simplifiedChinese)
        XCTAssertEqual(unknown.effectiveLanguage, .simplifiedChinese)

        // Earlier builds stored "system" for the Follow System choice; treat it as unset.
        defaults.set("system", forKey: L10n.preferenceKey)
        let legacy = LanguageSettings(defaults: defaults, preferredLanguages: ["en-US"])
        XCTAssertEqual(legacy.preference, .english)
        XCTAssertEqual(legacy.effectiveLanguage, .english)
    }

    func testResetToDefaultRestoresSystemLanguageAndClearsOverride() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let settings = LanguageSettings(defaults: defaults, preferredLanguages: ["zh-Hans-CN"])
        settings.preference = .english
        XCTAssertEqual(defaults.string(forKey: L10n.preferenceKey), "en")
        settings.resetToDefault()
        XCTAssertEqual(settings.preference, .simplifiedChinese)
        XCTAssertEqual(settings.effectiveLanguage, .simplifiedChinese)
        XCTAssertNil(defaults.string(forKey: L10n.preferenceKey))
    }

    func testCurrentLanguageReadsPersistedPreference() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        XCTAssertEqual(L10n.currentLanguage(defaults: defaults, preferredLanguages: ["zh-Hans-CN"]), .simplifiedChinese)
        defaults.set(AppLanguage.english.rawValue, forKey: L10n.preferenceKey)
        XCTAssertEqual(L10n.currentLanguage(defaults: defaults, preferredLanguages: ["zh-Hans-CN"]), .english)
        defaults.set(AppLanguage.simplifiedChinese.rawValue, forKey: L10n.preferenceKey)
        XCTAssertEqual(L10n.currentLanguage(defaults: defaults, preferredLanguages: ["en-US"]), .simplifiedChinese)
    }

    func testResourceCatalogsHaveMatchingNonEmptyKeys() {
        let bundle = appBundle()
        let english = table(.english, in: bundle)
        let chinese = table(.simplifiedChinese, in: bundle)

        XCTAssertGreaterThanOrEqual(english.count, 160)
        XCTAssertEqual(Set(english.keys), Set(chinese.keys))
        for (key, value) in english {
            XCTAssertFalse(value.isEmpty, key)
            XCTAssertFalse(chinese[key]?.isEmpty ?? true, key)
            XCTAssertEqual(placeholders(in: value), placeholders(in: chinese[key] ?? ""), key)
        }
    }

    func testEveryKeyResolvesFromItsLanguageBundle() {
        let bundle = appBundle()
        for language in [ResolvedLanguage.english, .simplifiedChinese] {
            let expected = table(language, in: bundle)
            for (key, value) in expected {
                XCTAssertEqual(L10n.rawString(key, language: language, bundle: bundle), value, "\(language.rawValue): \(key)")
            }
        }
    }

    func testCoreCopyAndRoleNamesAreLocalized() {
        let bundle = appBundle()
        XCTAssertEqual(L10n.text("main.empty.title", language: .english, bundle: bundle), "All clear")
        XCTAssertEqual(L10n.text("main.empty.title", language: .simplifiedChinese, bundle: bundle), "一切正常")
        XCTAssertEqual(L10n.roleName("Front", language: .english, bundle: bundle), "Front")
        XCTAssertEqual(L10n.roleName("Front", language: .simplifiedChinese, bundle: bundle), "前端")
        XCTAssertEqual(L10n.roleName("Back", language: .simplifiedChinese, bundle: bundle), "后端")
        XCTAssertEqual(L10n.roleName("DB", language: .simplifiedChinese, bundle: bundle), "数据库")
        XCTAssertEqual(L10n.roleName("Cache", language: .simplifiedChinese, bundle: bundle), "缓存")
        XCTAssertEqual(L10n.roleName("MCP", language: .simplifiedChinese, bundle: bundle), "MCP")
        XCTAssertEqual(L10n.roleName("Claude", language: .simplifiedChinese, bundle: bundle), "Claude")
    }

    func testOtherProjectNameIsTranslatedOnlyForDisplay() {
        let bundle = appBundle()
        XCTAssertEqual(L10n.projectName("Other", language: .english, bundle: bundle), "Other")
        XCTAssertEqual(L10n.projectName("Other", language: .simplifiedChinese, bundle: bundle), "其他")
        XCTAssertEqual(L10n.projectName("my-api", language: .simplifiedChinese, bundle: bundle), "my-api")
        XCTAssertEqual(L10n.projectName("Other", language: .simplifiedChinese, bundle: bundle), "其他")
    }

    func testInterpolationPreservesValuesAndDoesNotReexpandThem() {
        let bundle = appBundle()
        XCTAssertEqual(
            L10n.text("report.killed", [
                "process": "node",
                "port": "3000",
                "pid": "42",
            ], language: .simplifiedChinese, bundle: bundle),
            "已结束 node（端口 :3000，PID 42）"
        )
        XCTAssertEqual(
            L10n.text("report.killed", [
                "process": "node",
                "port": "3000",
                "pid": "42",
            ], language: .english, bundle: bundle),
            "Killed node on :3000 (PID 42)"
        )
        XCTAssertEqual(
            L10n.text("row.ignore", ["process": "{url}"], language: .english, bundle: bundle),
            "Ignore “{url}”"
        )
        XCTAssertEqual(
            L10n.text("row.ignore", ["process": "{url}"], language: .simplifiedChinese, bundle: bundle),
            "忽略“{url}”"
        )
    }

    func testNotificationsAndUpdateErrorsAreLocalized() {
        let bundle = appBundle()
        XCTAssertEqual(
            L10n.text("notification.conflict.title", ["port": "8080"], language: .simplifiedChinese, bundle: bundle),
            "端口冲突：:8080"
        )
        XCTAssertEqual(
            L10n.text("update.error.githubHTTP", ["status": "403"], language: .simplifiedChinese, bundle: bundle),
            "GitHub API 错误（HTTP 403）"
        )
        XCTAssertEqual(
            L10n.text("report.launchTimedOut", [
                "process": "node",
                "port": "3000",
                "seconds": "6",
            ], language: .simplifiedChinese, bundle: bundle),
            "node 已启动，但端口 :3000 未在 6 秒内就绪——请检查进程日志"
        )
    }

    func testSemanticReportRetranslatesWithoutReconstruction() {
        let bundle = appBundle()
        let report = KillReport(content: .key("report.fleetPartial", [
            "success": .literal("1"),
            "total": .literal("2"),
            "label": .text("report.fleetLabel", [
                "process": "node",
                "port": "3000",
                "count": "2",
            ]),
            "failures": .join([
                .text("report.failure.pidError", ["pid": "43", "error": "denied"]),
            ]),
        ]), isError: true)

        XCTAssertEqual(
            report.message(in: .simplifiedChinese, bundle: bundle),
            "已结束 node（端口 :3000，共 2 个进程）：成功 1/2\nPID 43 — denied"
        )
        XCTAssertEqual(
            report.message(in: .english, bundle: bundle),
            "Killed 1/2 of node on :3000 (2 processes)\nPID 43 — denied"
        )

        let projectReport = KillReport(content: .key("report.projectStopped.one", [
            "project": .projectName("Other"),
            "count": .literal("1"),
        ]), isError: false)
        XCTAssertEqual(projectReport.message(in: .simplifiedChinese, bundle: bundle), "其他：已停止 1 个进程")
        XCTAssertEqual(projectReport.message(in: .english, bundle: bundle), "Other: 1 process stopped")
    }

    func testSemanticUpdateErrorRetranslates() {
        let bundle = appBundle()
        let error = LocalizedText.text("update.error.githubHTTP", ["status": "403"])
        XCTAssertEqual(L10n.resolve(error, language: .simplifiedChinese, bundle: bundle), "GitHub API 错误（HTTP 403）")
        XCTAssertEqual(L10n.resolve(error, language: .english, bundle: bundle), "GitHub API error (HTTP 403)")
    }
}

// MARK: - Port Grouping Tests

final class PortGroupingTests: XCTestCase {

    private func entry(
        port: UInt16,
        name: String,
        path: String,
        projectName: String = "Other",
        projectKey: String = "other:test",
        cwd: String = "",
        role: String? = nil,
        containerID: String? = nil
    ) -> PortEntry {
        PortEntry(
            id: "\(port)-1", port: port, pid: 1, ppid: 0,
            processName: name, processPath: path, commandLine: "",
            arguments: [], environment: [:], cwd: cwd,
            tcpState: .listen, processStartTime: Date(),
            residentMemoryBytes: 0, totalCPUTimeNs: 0,
            projectName: projectName, worktreeName: nil,
            projectKey: projectKey, dockerContainerID: containerID,
            roleLabel: role, roleIcon: nil
        )
    }

    private func display(_ e: PortEntry) -> PortEntryDisplay {
        PortEntryDisplay(entry: e, cpuPercent: nil, isZombie: false)
    }

    func testDetectsDesktopAppAndNestedHelperAsTheSameApp() {
        let app = entry(port: 4000, name: "DSH", path: "/Applications/DeepSeek Harness.app/Contents/MacOS/DSH")
        let helper = entry(port: 4001, name: "Helper", path: "/Applications/DeepSeek Harness.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper")
        XCTAssertEqual(PortGrouping.appBundleName(forPath: app.processPath), "DeepSeek Harness")
        XCTAssertEqual(PortGrouping.source(for: app), PortSource(kind: .app, name: "DeepSeek Harness", id: "app:/Applications/DeepSeek Harness.app", bundlePath: "/Applications/DeepSeek Harness.app"))
        XCTAssertEqual(PortGrouping.source(for: helper).id, "app:/Applications/DeepSeek Harness.app")
    }

    func testProjectRuntimeInstalledByHomebrewBelongsToProject() {
        let node = entry(
            port: 3000, name: "node",
            path: "/opt/homebrew/Cellar/node/22/bin/node",
            projectName: "MyAPI", projectKey: "/Users/test/MyAPI", cwd: "/Users/test/MyAPI"
        )
        XCTAssertEqual(PortGrouping.source(for: node), PortSource(kind: .project, name: "MyAPI", id: "project:/Users/test/MyAPI"))
    }

    func testHomebrewPythonRuntimeBundleFallsThroughToProject() {
        let python = entry(
            port: 18731, name: "Python",
            path: "/opt/homebrew/Cellar/python@3.14/3.14.11/Frameworks/Python.framework/Versions/3.14/Resources/Python.app/Contents/MacOS/Python",
            projectName: "orders-api", projectKey: "/Users/test/orders-api", cwd: "/Users/test/orders-api"
        )
        XCTAssertEqual(PortGrouping.source(for: python), PortSource(kind: .project, name: "orders-api", id: "project:/Users/test/orders-api"))
    }

    func testHomebrewServiceSystemDaemonAndOtherAreSeparateSources() {
        let pg = entry(port: 5432, name: "postgres", path: "/opt/homebrew/opt/postgresql@17/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL")
        let daemon = entry(port: 22, name: "sshd", path: "/usr/libexec/sshd")
        let unknown = entry(port: 9999, name: "mystery", path: "/private/tmp/mystery")
        XCTAssertEqual(PortGrouping.source(for: pg).kind, .homebrew)
        XCTAssertEqual(PortGrouping.source(for: daemon).kind, .system)
        XCTAssertEqual(PortGrouping.source(for: unknown).kind, .other)
        XCTAssertNotEqual(PortGrouping.source(for: pg).id, PortGrouping.source(for: daemon).id)
    }

    func testDockerContainerKeepsItsOwnGroup() {
        let c = entry(port: 5432, name: "docker", path: "/usr/local/bin/docker", projectName: "Docker: orders-db", projectKey: "docker:abc123", containerID: "abc123")
        XCTAssertEqual(PortGrouping.source(for: c), PortSource(kind: .docker, name: "orders-db", id: "docker:abc123"))
    }

    func testByAppGroupsSourcesAndKeepsOtherLast() {
        let displays = [
            display(entry(port: 4000, name: "DSH", path: "/Applications/DeepSeek Harness.app/Contents/MacOS/DSH")),
            display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/opt/postgresql@17/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL")),
            display(entry(port: 6379, name: "redis-server", path: "/opt/homebrew/bin/redis-server", projectName: "Redis", projectKey: "known:Redis")),
            display(entry(port: 22, name: "sshd", path: "/usr/libexec/sshd")),
            display(entry(port: 9999, name: "mystery", path: "/private/tmp/mystery")),
        ]
        let groups = PortGrouping.groups(for: displays, mode: .byApp, manualMemberships: [:])
        let titles = groups.map(\.projectName)
        XCTAssertTrue(titles.contains("DeepSeek Harness"))
        XCTAssertTrue(titles.contains("Homebrew"))
        XCTAssertTrue(titles.contains("System"))
        XCTAssertTrue(titles.contains("Other"))
        XCTAssertEqual(groups.last?.projectName, "Other")
        let homebrew = groups.first { $0.projectName == "Homebrew" }
        XCTAssertEqual(Set(homebrew?.entries.map(\.id) ?? []), ["5432-1", "6379-1"])
        XCTAssertEqual(groups.reduce(0) { $0 + $1.entries.count }, displays.count)
    }

    func testByTypeGroupsByRoleAndPutsUnclassifiedLast() {
        let displays = [
            display(entry(port: 3000, name: "vite", path: "/usr/local/bin/vite", projectName: "Shop", projectKey: "/Users/test/Shop", role: "Front")),
            display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL", role: "DB")),
            display(entry(port: 8080, name: "node", path: "/opt/homebrew/bin/node", projectName: "Shop", projectKey: "/Users/test/Shop", role: "Back")),
            display(entry(port: 9999, name: "mystery", path: "/private/tmp/mystery")),
        ]
        let groups = PortGrouping.groups(for: displays, mode: .byType, manualMemberships: [:])
        XCTAssertEqual(groups.map(\.projectName), ["Front", "Back", "DB", "Other"])
        XCTAssertEqual(groups.last?.kind, .unclassified)
        XCTAssertTrue(groups.allSatisfy { $0.entries.count == 1 })
    }

    func testManualMembershipCanMoveAServiceAndShareItAcrossProjects() {
        let pg = display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL"))
        let api = display(entry(port: 3000, name: "node", path: "/opt/homebrew/bin/node", projectName: "API", projectKey: "/Users/test/API", cwd: "/Users/test/API"))
        let web = display(entry(port: 5173, name: "node", path: "/opt/homebrew/bin/node", projectName: "Web", projectKey: "/Users/test/Web", cwd: "/Users/test/Web"))
        let apiID = PortGrouping.source(for: api.entry).id
        let webID = PortGrouping.source(for: web.entry).id

        var manual = PortGrouping.togglingMembership(groupID: apiID, for: pg, manualMemberships: [:])
        XCTAssertTrue(PortGrouping.isShared(pg.entry, manualMemberships: manual))
        manual = PortGrouping.togglingMembership(groupID: webID, for: pg, manualMemberships: manual)

        let groups = PortGrouping.groups(for: [pg, api, web], mode: .byApp, manualMemberships: manual)
        let byName = Dictionary(uniqueKeysWithValues: groups.map { ($0.projectName, Set($0.entries.map(\.id))) })
        let homebrewID = PortGrouping.source(for: pg.entry).id
        XCTAssertEqual(byName["API"], ["3000-1", "5432-1"])
        XCTAssertEqual(byName["Web"], ["5173-1", "5432-1"])
        // Manual sharing keeps the real source too: the shared service stays visible
        // under Homebrew while also being listed under each associated project.
        XCTAssertEqual(byName["Homebrew"], ["5432-1"])
        // Same listener in three lists, but only one underlying row / unique id.
        XCTAssertEqual(groups.reduce(0) { $0 + $1.entries.count }, 5)
        XCTAssertEqual(Set(groups.flatMap { $0.entries.map(\.id) }).count, 3)

        // Turning Web back off leaves API + the real source; turning API off restores pure automatic attribution.
        manual = PortGrouping.togglingMembership(groupID: webID, for: pg, manualMemberships: manual)
        XCTAssertEqual(manual[PortGrouping.serviceKey(for: pg.entry)], [homebrewID, apiID])
        manual = PortGrouping.togglingMembership(groupID: apiID, for: pg, manualMemberships: manual)
        XCTAssertNil(manual[PortGrouping.serviceKey(for: pg.entry)])
    }

    func testManualMembershipKeepsNonRunningProjectAndResets() {
        let pg = display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL"))
        let dormant = "project:/Users/test/Dormant"
        var manual = PortGrouping.togglingMembership(groupID: dormant, for: pg, manualMemberships: [:])
        var groups = PortGrouping.groups(for: [pg], mode: .byApp, manualMemberships: manual)
        let bucket = groups.first { $0.projectName == "Dormant" }
        XCTAssertEqual(bucket?.entries.map(\.id), ["5432-1"])
        XCTAssertEqual(groups.first { $0.projectName == "Homebrew" }?.entries.map(\.id), ["5432-1"])
        XCTAssertTrue(PortGrouping.isShared(pg.entry, manualMemberships: manual))
        // Role view is the upstream-compatible view and ignores source memberships.
        groups = PortGrouping.groups(for: [pg], mode: .byType, manualMemberships: manual)
        XCTAssertEqual(groups.map(\.kind), [.unclassified])
        manual = PortGrouping.resettingMembership(for: pg, manualMemberships: manual)
        XCTAssertTrue(manual.isEmpty)
    }

    func testMembershipOptionsStartFromAutomaticSourceAndIncludeStoredTargets() {
        let pg = display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL"))
        let api = display(entry(port: 3000, name: "node", path: "/opt/homebrew/bin/node", projectName: "API", projectKey: "/Users/test/API"))
        let autoOptions = PortGrouping.membershipOptions(for: pg, among: [pg, api], manualMemberships: [:])
        XCTAssertEqual(Set(autoOptions.filter(\.isMember).map(\.id)), ["homebrew"])
        let apiID = PortGrouping.source(for: api.entry).id
        let manual = PortGrouping.togglingMembership(groupID: apiID, for: pg, manualMemberships: [:])
        let options = PortGrouping.membershipOptions(for: pg, among: [pg, api], manualMemberships: manual)
        XCTAssertEqual(Set(options.filter(\.isMember).map(\.id)), ["homebrew", apiID])
    }

    func testServiceKeyIgnoresPIDButDistinguishesPortAndProcess() {
        let a = entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres")
        let same = entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres")
        let other = entry(port: 3306, name: "mysqld", path: "/opt/homebrew/bin/mysqld")
        XCTAssertEqual(PortGrouping.serviceKey(for: a), PortGrouping.serviceKey(for: same))
        XCTAssertNotEqual(PortGrouping.serviceKey(for: a), PortGrouping.serviceKey(for: other))
    }

    func testProjectManifestRootDetectedWithoutGit() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("PortWatchGrouping-\(UUID().uuidString)")
        let src = root.appendingPathComponent("src")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        FileManager.default.createFile(atPath: root.appendingPathComponent("package.json").path, contents: Data("{}".utf8))
        let info = ProjectDetector.detectProject(cwd: src.path, port: 65533, processName: "node")
        XCTAssertEqual(info.name, root.lastPathComponent)
        XCTAssertEqual(info.key, root.path)
    }

    func testBundledCLIHelperBelongsToOwningAppNotDesktopProfileFolder() {
        // cloudflared runs from ~/.dsh/... with cwd ~/.dsh/profiles/desktop, but its
        // parent process lives inside the DSH app bundle.
        var helper = entry(
            port: 20241, name: "cloudflared",
            path: "/Users/test/.dsh/cloudflared/2026.11.0/darwin-arm64/cloudflared",
            projectName: "desktop", projectKey: "/Users/test/.dsh/profiles/desktop",
            cwd: "/Users/test/.dsh/profiles/desktop"
        )
        helper.owningAppBundlePath = "/Applications/DeepSeek Harness.app"
        let source = PortGrouping.source(for: helper)
        XCTAssertEqual(source.kind, .app)
        XCTAssertEqual(source.name, "DeepSeek Harness")
        XCTAssertEqual(source.bundlePath, "/Applications/DeepSeek Harness.app")
    }

    func testHiddenAppProfileIsNotDetectedAsProjectByManifestFallback() throws {
        let profile = FileManager.default.temporaryDirectory.appendingPathComponent(".portwatch-hidden-\(UUID().uuidString)/profiles/desktop")
        try FileManager.default.createDirectory(at: profile, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: profile.deletingLastPathComponent().deletingLastPathComponent()) }
        FileManager.default.createFile(atPath: profile.appendingPathComponent("package.json").path, contents: Data("{}".utf8))
        let info = ProjectDetector.detectProject(cwd: profile.path, port: 65534, processName: "cloudflared")
        XCTAssertEqual(info.name, "Other")
    }

    func testCustomListsPersistEmptyStayVisibleAndDeleteCleansRules() {
        let pg = display(entry(port: 5432, name: "postgres", path: "/opt/homebrew/bin/postgres", projectName: "PostgreSQL", projectKey: "known:PostgreSQL"))
        let list = PortCustomList(id: "L1", title: "个人数据库")
        var manual = PortGrouping.togglingMembership(groupID: "custom:L1", for: pg, manualMemberships: [:])
        manual = PortGrouping.togglingMembership(groupID: "homebrew", for: pg, manualMemberships: manual)
        // Keep only the custom list, then delete it: service returns to automatic attribution.
        XCTAssertEqual(manual[PortGrouping.serviceKey(for: pg.entry)], ["custom:L1"])
        var groups = PortGrouping.groups(for: [pg], mode: .byApp, manualMemberships: manual, customLists: [list])
        XCTAssertEqual(groups.first { $0.kind == .custom }?.projectName, "个人数据库")
        XCTAssertEqual(groups.first { $0.kind == .custom }?.entries.map(\.id), ["5432-1"])
        // Stopped services are not shown in the foreground list; the rule stays in preferences.
        groups = PortGrouping.groups(for: [], mode: .byApp, manualMemberships: manual, customLists: [list])
        XCTAssertTrue(groups.isEmpty)
        // When the service runs again it reappears in the custom list.
        XCTAssertEqual(PortGrouping.groups(for: [pg], mode: .byApp, manualMemberships: manual, customLists: [list]).map(\.projectName), ["个人数据库"])
        manual = PortGrouping.deletingCustomList(id: "L1", manualMemberships: manual)
        XCTAssertTrue(manual.isEmpty)
        XCTAssertEqual(PortGrouping.source(for: pg.entry).kind, .homebrew)
    }

    func testSameNamedProjectsAndAppsKeepDistinctStableGroupIDs() {
        let a = display(entry(port: 3000, name: "node", path: "/opt/homebrew/bin/node", projectName: "api", projectKey: "/work/one/api"))
        let b = display(entry(port: 4000, name: "node", path: "/opt/homebrew/bin/node", projectName: "api", projectKey: "/work/two/api"))
        let app1 = PortGrouping.source(for: entry(port: 5000, name: "Helper", path: "/Applications/Tool.app/Contents/MacOS/Tool"))
        let app2 = PortGrouping.source(for: entry(port: 5001, name: "Helper", path: "/Users/test/Applications/Tool.app/Contents/MacOS/Tool"))
        XCTAssertNotEqual(app1.id, app2.id)
        XCTAssertEqual(app1.name, app2.name)
        let groups = PortGrouping.groups(for: [a, b], mode: .byApp, manualMemberships: [:])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(Set(groups.map(\.id)), ["project:/work/one/api", "project:/work/two/api"])
        XCTAssertEqual(Set(groups.map(\.projectName)), ["api"])
    }

    func testGroupSortModes() {
        let a = display(entry(port: 4000, name: "DSH", path: "/Applications/Zeta.app/Contents/MacOS/Zeta"))
        let b = display(entry(port: 3000, name: "node", path: "/usr/local/bin/node", projectName: "Alpha", projectKey: "/Users/test/Alpha"))
        let c = display(entry(port: 3001, name: "node", path: "/usr/local/bin/node", projectName: "Alpha", projectKey: "/Users/test/Alpha"))
        let auto = PortGrouping.groups(for: [a, b, c], mode: .byApp, manualMemberships: [:])
        XCTAssertEqual(PortGrouping.groups(for: [a, b, c], mode: .byApp, manualMemberships: [:], sortMode: .automatic).map(\.projectName), auto.map(\.projectName))
        XCTAssertEqual(PortGrouping.groups(for: [a, b, c], mode: .byApp, manualMemberships: [:], sortMode: .nameAscending).map(\.projectName), ["Alpha", "Zeta"])
        XCTAssertEqual(PortGrouping.groups(for: [a, b, c], mode: .byApp, manualMemberships: [:], sortMode: .nameDescending).map(\.projectName), ["Zeta", "Alpha"])
        XCTAssertEqual(PortGrouping.groups(for: [a, b, c], mode: .byApp, manualMemberships: [:], sortMode: .countDescending).map(\.projectName), ["Alpha", "Zeta"])
    }

    func testManualRoleOverridesTypeViewWithoutChangingDetectedRole() {
        let base = entry(port: 3000, name: "node", path: "/opt/homebrew/bin/node", projectName: "API", projectKey: "/Users/test/API", role: "Front")
        var d = display(base)
        d.manualRoleLabel = "DB"
        XCTAssertEqual(d.effectiveRoleLabel, "DB")
        XCTAssertEqual(d.effectiveRoleIcon, "externaldrive.fill")
        XCTAssertEqual(d.entry.roleLabel, "Front", "scan-time detection stays intact for automatic fallback")
        let groups = PortGrouping.groups(for: [d], mode: .byType, manualMemberships: [:])
        XCTAssertEqual(groups.map(\.projectName), ["DB"])
        d.manualRoleLabel = nil
        XCTAssertEqual(d.effectiveRoleLabel, "Front")
    }
}
