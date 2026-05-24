import Foundation
import Testing
@testable import UsageCore

@Suite("Usage parsing")
struct UsageCoreTests {
    @Test("Parses Codex token_count rate limits")
    func parsesCodexTokenCount() throws {
        let reader = UsageReader()
        let line = """
        {"timestamp":"2026-05-20T20:12:45.239Z","type":"event_msg","payload":{"type":"token_count","info":{},"rate_limits":{"primary":{"used_percent":16.0,"window_minutes":300,"resets_at":1779323518},"secondary":{"used_percent":3.0,"window_minutes":10080,"resets_at":1779910318},"plan_type":"plus"}}}
        """

        let snapshot = try #require(reader.parseCodexLine(line))
        #expect(snapshot.source == "Codex")
        #expect(snapshot.fiveHour?.usedPercent == 16)
        #expect(snapshot.sevenDay?.usedPercent == 3)
        let updatedAt = try #require(snapshot.updatedAt)
        #expect(abs(updatedAt.timeIntervalSince1970 - 1779307965.239) < 0.001)
        #expect(snapshot.health == "OK (plus)")
    }

    @Test("Ignores non-token_count Codex events")
    func ignoresNonTokenCountEvents() {
        let reader = UsageReader()
        let line = #"{"timestamp":"2026-05-20T20:12:45.239Z","type":"event_msg","payload":{"type":"agent_reasoning"}}"#
        #expect(reader.parseCodexLine(line) == nil)
    }

    @Test("Reads Claude sanitized cache")
    func readsClaudeCache() throws {
        let root = try temporaryHome()
        let claude = root.appendingPathComponent(".claude", isDirectory: true)
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        let cache = claude.appendingPathComponent("usage-status.json")
        try """
        {"updated_at":1779480000,"model":"Sonnet 4.6","context_window":{"remaining_percentage":85},"rate_limits":{"five_hour":{"used_percentage":69,"resets_at":1779483600},"seven_day":{"used_percentage":38,"resets_at":1779580800}}}
        """.write(to: cache, atomically: true, encoding: .utf8)

        let reader = UsageReader(homeDirectory: root)
        let snapshot = reader.readClaude(now: Date(timeIntervalSince1970: 1779480001))

        #expect(snapshot.model == "Sonnet 4.6")
        #expect(snapshot.fiveHour?.usedPercent == 69)
        #expect(snapshot.sevenDay?.usedPercent == 38)
        #expect(snapshot.health == "OK")
    }

    @Test("Missing Claude cache is unavailable")
    func missingClaudeCache() throws {
        let reader = UsageReader(homeDirectory: try temporaryHome())
        let snapshot = reader.readClaude()
        #expect(!snapshot.isAvailable)
        #expect(snapshot.titleFragment() == "--")
    }

    @Test("Stale snapshot title is hidden")
    func staleSnapshotTitleIsHidden() {
        let snapshot = UsageSnapshot(
            source: "Claude",
            fiveHour: LimitWindow(usedPercent: 69, resetsAt: nil),
            sevenDay: LimitWindow(usedPercent: 38, resetsAt: nil),
            updatedAt: nil,
            health: "Stale: test"
        )

        #expect(snapshot.titleFragment() == "--")
    }

    @Test("Available snapshot reports remaining percentages")
    func availableSnapshotTitleFragment() {
        let snapshot = UsageSnapshot(
            source: "Claude",
            fiveHour: LimitWindow(usedPercent: 69, resetsAt: Date(timeIntervalSinceNow: 3600)),
            sevenDay: LimitWindow(usedPercent: 38, resetsAt: Date(timeIntervalSinceNow: 7 * 86400)),
            updatedAt: Date(),
            health: "OK"
        )

        #expect(snapshot.titleFragment() == "31·62")
    }

    @Test("Malformed Claude cache is unavailable")
    func malformedClaudeCache() throws {
        let root = try temporaryHome()
        let claude = root.appendingPathComponent(".claude", isDirectory: true)
        try FileManager.default.createDirectory(at: claude, withIntermediateDirectories: true)
        try "{not json".write(to: claude.appendingPathComponent("usage-status.json"), atomically: true, encoding: .utf8)

        let snapshot = UsageReader(homeDirectory: root).readClaude()
        #expect(!snapshot.isAvailable)
        #expect(snapshot.health == "Claude cache is malformed")
    }

    @Test("Expired reset timestamp reports due now")
    func expiredResetTimestamp() {
        let window = LimitWindow(usedPercent: 91, resetsAt: Date(timeIntervalSince1970: 100))
        #expect(window.resetDescription(now: Date(timeIntervalSince1970: 200)) == "reset due now")
    }

    private func temporaryHome() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("usage-menu-bar-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
