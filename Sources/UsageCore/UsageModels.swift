import Foundation

public struct LimitWindow: Equatable {
    public let usedPercent: Int
    public let resetsAt: Date?

    public init(usedPercent: Int, resetsAt: Date?) {
        self.usedPercent = max(0, min(100, usedPercent))
        self.resetsAt = resetsAt
    }

    public var remainingPercent: Int {
        max(0, 100 - usedPercent)
    }

    public func resetDescription(now: Date = Date()) -> String {
        guard let resetsAt else {
            return "unknown reset"
        }

        let seconds = Int(resetsAt.timeIntervalSince(now))
        if seconds <= 0 {
            return "reset due now"
        }

        let minutes = seconds / 60
        let hours = minutes / 60
        let days = hours / 24

        if days > 0 {
            return "\(days)d \(hours % 24)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes % 60)m"
        }
        return "\(max(1, minutes))m"
    }
}

public struct UsageSnapshot: Equatable {
    public let source: String
    public let fiveHour: LimitWindow?
    public let sevenDay: LimitWindow?
    public let updatedAt: Date?
    public let model: String?
    public let health: String

    public init(
        source: String,
        fiveHour: LimitWindow?,
        sevenDay: LimitWindow?,
        updatedAt: Date?,
        model: String? = nil,
        health: String
    ) {
        self.source = source
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.updatedAt = updatedAt
        self.model = model
        self.health = health
    }

    public var isAvailable: Bool {
        fiveHour != nil && sevenDay != nil
    }

    public var shouldDisplayInMenuBar: Bool {
        isAvailable && !health.hasPrefix("Stale")
    }

    public func titleFragment() -> String {
        guard shouldDisplayInMenuBar, let fiveHour, let sevenDay else {
            return "--"
        }
        return "\(fiveHour.remainingPercent)·\(sevenDay.remainingPercent)"
    }
}

public struct UsageState: Equatable {
    public let codex: UsageSnapshot
    public let claude: UsageSnapshot

    public init(codex: UsageSnapshot, claude: UsageSnapshot) {
        self.codex = codex
        self.claude = claude
    }

    public var menuBarTitle: String {
        "\(codex.titleFragment())   \(claude.titleFragment())"
    }
}
