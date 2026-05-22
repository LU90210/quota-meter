import AppKit
import Foundation
import UsageCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem?
    private let reader = UsageReader()
    private var timer: Timer?
    private var latestState: UsageState?
    private var codexIcon: NSImage?
    private var claudeIcon: NSImage?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        loadIcons()
        createStatusItem()
        refresh()

        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
    }

    private func createStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = "QuotaMeter"
        item.isVisible = true

        if let button = item.button {
            button.font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            button.imagePosition = .imageLeft
            button.title = ""
        }

        statusItem = item
    }

    private func loadIcons() {
        let side: CGFloat = 16
        if let url = Bundle.main.url(forResource: "codex", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: side, height: side)
            image.isTemplate = true
            codexIcon = image
        }
        if let url = Bundle.main.url(forResource: "claude", withExtension: "png"),
           let image = NSImage(contentsOf: url) {
            image.size = NSSize(width: side, height: side)
            image.isTemplate = false
            claudeIcon = image
        }
    }

    private func refresh() {
        let state = reader.readState()
        latestState = state
        statusItem?.button?.attributedTitle = buildAttributedTitle(for: state)
        statusItem?.menu = buildMenu(for: state)
    }

    private func buildAttributedTitle(for state: UsageState) -> NSAttributedString {
        let result = NSMutableAttributedString()
        appendSource(state.codex, icon: codexIcon, into: result)
        result.append(plainText("   "))
        appendSource(state.claude, icon: claudeIcon, into: result)
        return result
    }

    private func appendSource(_ snapshot: UsageSnapshot, icon: NSImage?, into output: NSMutableAttributedString) {
        if let icon {
            output.append(attributedIcon(icon))
            output.append(plainText(" "))
        }
        output.append(numbersFragment(for: snapshot))
    }

    private func attributedIcon(_ image: NSImage) -> NSAttributedString {
        let attachment = NSTextAttachment()
        attachment.image = image
        let side: CGFloat = 14
        attachment.bounds = CGRect(x: 0, y: -3, width: side, height: side)
        return NSAttributedString(attachment: attachment)
    }

    private func plainText(_ string: String) -> NSAttributedString {
        NSAttributedString(
            string: string,
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
                .foregroundColor: NSColor.labelColor
            ]
        )
    }

    private func numbersFragment(for snapshot: UsageSnapshot) -> NSAttributedString {
        let regularFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        let boldFont = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .semibold)
        guard snapshot.shouldDisplayInMenuBar,
              let five = snapshot.fiveHour,
              let seven = snapshot.sevenDay else {
            return NSAttributedString(
                string: "--",
                attributes: [
                    .font: regularFont,
                    .foregroundColor: NSColor.secondaryLabelColor
                ]
            )
        }
        let result = NSMutableAttributedString()
        result.append(NSAttributedString(
            string: "\(five.remainingPercent)",
            attributes: [.font: boldFont, .foregroundColor: colorForRemaining(five.remainingPercent)]
        ))
        result.append(NSAttributedString(
            string: "·",
            attributes: [.font: regularFont, .foregroundColor: NSColor.secondaryLabelColor]
        ))
        result.append(NSAttributedString(
            string: "\(seven.remainingPercent)",
            attributes: [.font: boldFont, .foregroundColor: colorForRemaining(seven.remainingPercent)]
        ))
        return result
    }

    private func buildMenu(for state: UsageState) -> NSMenu {
        let menu = NSMenu()

        appendSnapshot(state.codex, to: menu)
        menu.addItem(.separator())
        appendSnapshot(state.claude, to: menu)
        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "Refresh Now", action: #selector(refreshFromMenu), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func appendSnapshot(_ snapshot: UsageSnapshot, to menu: NSMenu) {
        let header = NSMenuItem()
        header.attributedTitle = NSAttributedString(
            string: snapshot.source,
            attributes: [
                .font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize),
                .foregroundColor: snapshot.shouldDisplayInMenuBar ? NSColor.labelColor : NSColor.systemRed
            ]
        )
        header.isEnabled = false
        menu.addItem(header)

        if let model = snapshot.model, !model.isEmpty {
            menu.addItem(disabled("Model: \(model)"))
        }

        menu.addItem(windowItem(label: "5h", window: snapshot.fiveHour))
        menu.addItem(windowItem(label: "7d", window: snapshot.sevenDay))
        menu.addItem(disabled("Updated: \(formatUpdated(snapshot.updatedAt))"))

        let healthItem = NSMenuItem()
        healthItem.attributedTitle = NSAttributedString(
            string: "Health: \(snapshot.health)",
            attributes: [
                .foregroundColor: snapshot.health.hasPrefix("OK") ? NSColor.systemGreen : NSColor.systemOrange
            ]
        )
        healthItem.isEnabled = false
        menu.addItem(healthItem)
    }

    private func windowItem(label: String, window: LimitWindow?) -> NSMenuItem {
        guard let window else {
            return disabled("\(label): --")
        }

        let item = NSMenuItem()
        let text = "\(label): \(window.usedPercent)% used, \(window.remainingPercent)% left, reset \(window.resetDescription())"
        item.attributedTitle = NSAttributedString(
            string: text,
            attributes: [.foregroundColor: color(for: window.usedPercent)]
        )
        item.isEnabled = false
        return item
    }

    private func disabled(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func color(for usedPercent: Int) -> NSColor {
        if usedPercent < 40 {
            return .systemGreen
        }
        if usedPercent <= 70 {
            return .systemOrange
        }
        return .systemRed
    }

    private func colorForRemaining(_ left: Int) -> NSColor {
        if left > 60 {
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor.systemGreen
                    : NSColor(srgbRed: 0.08, green: 0.55, blue: 0.20, alpha: 1.0)
            }
        }
        if left >= 30 {
            return NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                return isDark
                    ? NSColor.systemOrange
                    : NSColor(srgbRed: 0.78, green: 0.42, blue: 0.0, alpha: 1.0)
            }
        }
        return NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return isDark
                ? NSColor.systemRed
                : NSColor(srgbRed: 0.78, green: 0.10, blue: 0.10, alpha: 1.0)
        }
    }

    private func formatUpdated(_ date: Date?) -> String {
        guard let date else {
            return "unknown"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }

    @objc private func refreshFromMenu() {
        refresh()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

@main
enum UsageMenuBarMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
        _ = delegate
    }
}
