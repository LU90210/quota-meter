import Foundation

public enum UsageReaderError: Error {
    case unreadable
}

public final class UsageReader {
    private let homeDirectory: URL
    private let fileManager: FileManager

    public init(
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default
    ) {
        self.homeDirectory = homeDirectory
        self.fileManager = fileManager
    }

    public func readState(now: Date = Date()) -> UsageState {
        UsageState(
            codex: readCodex(now: now),
            claude: readClaude(now: now)
        )
    }

    public func readCodex(now: Date = Date()) -> UsageSnapshot {
        let sessionsURL = homeDirectory.appendingPathComponent(".codex/sessions", isDirectory: true)
        guard let files = jsonlFiles(under: sessionsURL), !files.isEmpty else {
            return UsageSnapshot(source: "Codex", fiveHour: nil, sevenDay: nil, updatedAt: nil, health: "No Codex session logs found")
        }

        let sortedFiles = files.sorted { lhs, rhs in
            modificationDate(lhs) > modificationDate(rhs)
        }

        for file in sortedFiles {
            if let snapshot = latestCodexSnapshot(in: file) {
                if isExpired(snapshot, now: now) {
                    return UsageSnapshot(
                        source: snapshot.source,
                        fiveHour: snapshot.fiveHour,
                        sevenDay: snapshot.sevenDay,
                        updatedAt: snapshot.updatedAt,
                        model: snapshot.model,
                        health: "Stale: latest Codex rate limit reset has passed"
                    )
                }
                return snapshot
            }
        }

        return UsageSnapshot(source: "Codex", fiveHour: nil, sevenDay: nil, updatedAt: nil, health: "No Codex token_count rate limit events found")
    }

    public func readClaude(now: Date = Date()) -> UsageSnapshot {
        let cacheURL = homeDirectory.appendingPathComponent(".claude/usage-status.json")
        guard let data = try? Data(contentsOf: cacheURL) else {
            return UsageSnapshot(source: "Claude", fiveHour: nil, sevenDay: nil, updatedAt: nil, health: "Claude cache not written yet")
        }

        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let rateLimits = object["rate_limits"] as? [String: Any] else {
            return UsageSnapshot(source: "Claude", fiveHour: nil, sevenDay: nil, updatedAt: nil, health: "Claude cache is malformed")
        }

        let updatedAt = secondsDate(object["updated_at"])
        let fiveHour = parseLimit(rateLimits["five_hour"] as? [String: Any], usedKey: "used_percentage", resetKey: "resets_at")
        let sevenDay = parseLimit(rateLimits["seven_day"] as? [String: Any], usedKey: "used_percentage", resetKey: "resets_at")
        let model = object["model"] as? String

        var health = "OK"
        if let updatedAt, now.timeIntervalSince(updatedAt) > 6 * 60 * 60 {
            health = "Stale: Claude statusline has not refreshed in over 6h"
        } else if let snapshotUpdatedAt = updatedAt, snapshotUpdatedAt > now.addingTimeInterval(60) {
            health = "Stale: Claude cache timestamp is in the future"
        } else if fiveHour == nil || sevenDay == nil {
            health = "Claude cache is missing rate limit fields"
        }

        return UsageSnapshot(
            source: "Claude",
            fiveHour: fiveHour,
            sevenDay: sevenDay,
            updatedAt: updatedAt,
            model: model,
            health: health
        )
    }

    private func jsonlFiles(under root: URL) -> [URL]? {
        guard let enumerator = fileManager.enumerator(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        var files: [URL] = []
        for case let url as URL in enumerator {
            guard url.pathExtension == "jsonl" else { continue }
            files.append(url)
        }
        return files
    }

    private func latestCodexSnapshot(in file: URL) -> UsageSnapshot? {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else {
            return nil
        }

        for line in text.split(separator: "\n", omittingEmptySubsequences: true).reversed() {
            guard let snapshot = parseCodexLine(String(line)) else {
                continue
            }
            return snapshot
        }
        return nil
    }

    public func parseCodexLine(_ line: String) -> UsageSnapshot? {
        guard let data = line.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["payload"] as? [String: Any],
              payload["type"] as? String == "token_count",
              let rateLimits = payload["rate_limits"] as? [String: Any] else {
            return nil
        }

        let primary = parseLimit(rateLimits["primary"] as? [String: Any], usedKey: "used_percent", resetKey: "resets_at")
        let secondary = parseLimit(rateLimits["secondary"] as? [String: Any], usedKey: "used_percent", resetKey: "resets_at")
        let updatedAt = isoDate(root["timestamp"] as? String)
        let planType = rateLimits["plan_type"] as? String
        let health = planType.map { "OK (\($0))" } ?? "OK"

        return UsageSnapshot(
            source: "Codex",
            fiveHour: primary,
            sevenDay: secondary,
            updatedAt: updatedAt,
            model: nil,
            health: health
        )
    }

    private func parseLimit(_ object: [String: Any]?, usedKey: String, resetKey: String) -> LimitWindow? {
        guard let object, let used = number(object[usedKey]) else {
            return nil
        }

        let resetDate = secondsDate(object[resetKey])
        return LimitWindow(usedPercent: Int(used.rounded()), resetsAt: resetDate)
    }

    private func number(_ value: Any?) -> Double? {
        switch value {
        case let value as Double:
            return value
        case let value as Int:
            return Double(value)
        case let value as String:
            return Double(value)
        default:
            return nil
        }
    }

    private func secondsDate(_ value: Any?) -> Date? {
        guard let seconds = number(value), seconds > 0 else {
            return nil
        }
        return Date(timeIntervalSince1970: seconds)
    }

    private func isoDate(_ string: String?) -> Date? {
        guard let string else {
            return nil
        }

        let fractionalFormatter = ISO8601DateFormatter()
        fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractionalFormatter.date(from: string) {
            return date
        }

        return ISO8601DateFormatter().date(from: string)
    }

    private func modificationDate(_ url: URL) -> Date {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
        return values?.contentModificationDate ?? .distantPast
    }

    private func isExpired(_ snapshot: UsageSnapshot, now: Date) -> Bool {
        let dates = [snapshot.fiveHour?.resetsAt, snapshot.sevenDay?.resetsAt].compactMap { $0 }
        guard !dates.isEmpty else {
            return false
        }
        return dates.allSatisfy { $0 < now }
    }
}
