import AppKit
import QuartzCore

enum ComposeHotspot: String, CaseIterable, Identifiable {
    case toField
    case subjectField
    case formattingRow
    case editorCenter
    case editorLowerLeft
    case sendButton

    var id: String { rawValue }

    var title: String {
        switch self {
        case .toField: return "To"
        case .subjectField: return "Subject"
        case .formattingRow: return "Formatting"
        case .editorCenter: return "Editor"
        case .editorLowerLeft: return "Lower Left"
        case .sendButton: return "Send"
        }
    }
}

@MainActor
final class MailComposeWindowController: NSObject {
    let window: NSWindow
    let rootView: MailComposeView

    override init() {
        let size = NSSize(width: 560, height: 430)
        window = NSWindow(
            contentRect: NSRect(origin: CGPoint(x: 260, y: 220), size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        rootView = MailComposeView(frame: NSRect(origin: .zero, size: size))
        super.init()

        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.ignoresMouseEvents = false
        window.isMovableByWindowBackground = true
        window.collectionBehavior = [.managed, .participatesInCycle]
        window.level = .normal

        rootView.autoresizingMask = [.width, .height]
        window.contentView = rootView
    }

    var isVisible: Bool {
        window.isVisible
    }

    func show(on screen: NSScreen, animated: Bool) {
        let finalFrame = centeredFrame(on: screen)
        if animated {
            let startFrame = CGRect(
                x: finalFrame.midX - (finalFrame.width * 0.44),
                y: finalFrame.midY - (finalFrame.height * 0.44),
                width: finalFrame.width * 0.88,
                height: finalFrame.height * 0.88
            )
            window.alphaValue = 0
            window.setFrame(startFrame, display: true)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.26
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                window.animator().alphaValue = 1
                window.animator().setFrame(finalFrame, display: true)
            }
        } else {
            window.alphaValue = 1
            window.setFrame(finalFrame, display: true)
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func hide(animated: Bool) {
        guard window.isVisible else { return }
        if animated {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.16
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                window.animator().alphaValue = 0
            }, completionHandler: {
                Task { @MainActor in
                    self.window.orderOut(nil)
                    self.window.alphaValue = 1
                }
            })
        } else {
            window.orderOut(nil)
        }
    }

    @discardableResult
    func moveToNextScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard screens.count > 1 else { return nil }
        let currentID = preferredScreen()?.swoopyID ?? screens[0].swoopyID
        guard let index = screens.firstIndex(where: { $0.swoopyID == currentID }) else { return nil }
        let next = screens[(index + 1) % screens.count]
        show(on: next, animated: true)
        return next
    }

    func preferredScreen() -> NSScreen? {
        let mid = CGPoint(x: window.frame.midX, y: window.frame.midY)
        return NSScreen.screens.first(where: { $0.frame.contains(mid) }) ?? window.screen ?? NSScreen.main
    }

    func currentFrameInScreen() -> CGRect? {
        window.isVisible ? window.frame : nil
    }

    func hotspotScreenPoint(_ hotspot: ComposeHotspot) -> CGPoint? {
        guard window.isVisible else { return nil }
        let localPoint = rootView.hotspotPoint(for: hotspot)
        let windowPoint = rootView.convert(localPoint, to: nil)
        return window.convertToScreen(NSRect(origin: windowPoint, size: .zero)).origin
    }

    func approachPointFromRight() -> CGPoint? {
        guard window.isVisible else { return nil }
        let frame = window.frame
        return CGPoint(x: frame.maxX + 170, y: frame.midY + 10)
    }

    func approachPointFromLowerLeft() -> CGPoint? {
        guard window.isVisible else { return nil }
        let frame = window.frame
        return CGPoint(x: frame.minX - 120, y: frame.minY - 70)
    }

    private func centeredFrame(on screen: NSScreen) -> CGRect {
        let visible = screen.visibleFrame
        let size = window.frame.size
        return CGRect(
            x: visible.midX - size.width / 2,
            y: visible.midY - size.height / 2 + 12,
            width: size.width,
            height: size.height
        )
    }
}

@MainActor
final class MailComposeView: NSView {
    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func hotspotPoint(for hotspot: ComposeHotspot) -> CGPoint {
        let card = composeCardRect
        switch hotspot {
        case .toField:
            return CGPoint(x: card.minX + 132, y: card.minY + 82)
        case .subjectField:
            return CGPoint(x: card.minX + 96, y: card.minY + 142)
        case .formattingRow:
            return CGPoint(x: card.minX + 210, y: card.minY + 192)
        case .editorCenter:
            return CGPoint(x: card.midX, y: card.minY + 292)
        case .editorLowerLeft:
            return CGPoint(x: card.minX + 64, y: card.maxY - 66)
        case .sendButton:
            return CGPoint(x: card.maxX - 48, y: card.minY + 36)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let card = composeCardRect
        let cardPath = NSBezierPath(roundedRect: card, xRadius: 22, yRadius: 22)
        NSColor.white.withAlphaComponent(0.96).setFill()
        cardPath.fill()
        NSColor.black.withAlphaComponent(0.08).setStroke()
        cardPath.lineWidth = 1
        cardPath.stroke()

        drawTrafficLights(in: card)
        drawTopToolbar(in: card)
        drawAddressFields(in: card)
        drawFormattingBar(in: card)
        drawEditorHints(in: card)
        drawSendButton(in: card)
    }

    private var composeCardRect: CGRect {
        bounds.insetBy(dx: 24, dy: 22)
    }

    private func drawTrafficLights(in card: CGRect) {
        let colors: [NSColor] = [
            NSColor(calibratedRed: 0.98, green: 0.36, blue: 0.33, alpha: 1),
            NSColor(calibratedRed: 0.97, green: 0.74, blue: 0.23, alpha: 1),
            NSColor(calibratedRed: 0.19, green: 0.83, blue: 0.34, alpha: 1),
        ]
        for (index, color) in colors.enumerated() {
            let circle = NSBezierPath(
                ovalIn: CGRect(
                    x: card.minX + 18 + CGFloat(index) * 18,
                    y: card.minY + 20,
                    width: 11,
                    height: 11
                )
            )
            color.setFill()
            circle.fill()
        }
    }

    private func drawTopToolbar(in card: CGRect) {
        let iconY = card.minY + 24
        let iconStartX = card.minX + 188
        let iconSpacing: CGFloat = 42

        let labels = ["↩", "Aa", "☺", "▤", "✎", "⤴"]
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.48, alpha: 1),
        ]

        for (index, label) in labels.enumerated() {
            let point = CGPoint(x: iconStartX + CGFloat(index) * iconSpacing, y: iconY)
            NSString(string: label).draw(at: point, withAttributes: attributes)
        }

        let divider = NSBezierPath()
        divider.move(to: CGPoint(x: card.minX, y: card.minY + 52))
        divider.line(to: CGPoint(x: card.maxX, y: card.minY + 52))
        NSColor.black.withAlphaComponent(0.08).setStroke()
        divider.lineWidth = 1
        divider.stroke()
    }

    private func drawAddressFields(in card: CGRect) {
        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .regular),
            .foregroundColor: NSColor(calibratedWhite: 0.42, alpha: 1),
        ]
        let chipAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 0.16, alpha: 1),
        ]

        let rows: [(String, CGFloat)] = [
            ("To:", 78),
            ("Cc:", 112),
            ("Subject:", 146),
        ]
        for row in rows {
            NSString(string: row.0).draw(
                at: CGPoint(x: card.minX + 18, y: card.minY + row.1),
                withAttributes: labelAttributes
            )
            let line = NSBezierPath()
            let y = card.minY + row.1 + 23
            line.move(to: CGPoint(x: card.minX + 18, y: y))
            line.line(to: CGPoint(x: card.maxX - 18, y: y))
            NSColor.black.withAlphaComponent(0.08).setStroke()
            line.lineWidth = 1
            line.stroke()
        }

        let chipRect = CGRect(x: card.minX + 64, y: card.minY + 69, width: 104, height: 22)
        let chip = NSBezierPath(roundedRect: chipRect, xRadius: 5, yRadius: 5)
        NSColor(calibratedRed: 0.77, green: 0.88, blue: 1.0, alpha: 1).setFill()
        chip.fill()
        NSColor(calibratedRed: 0.46, green: 0.71, blue: 1.0, alpha: 1).setStroke()
        chip.lineWidth = 1
        chip.stroke()
        NSString(string: "Phil Zakharchenko")
            .draw(at: CGPoint(x: chipRect.minX + 8, y: chipRect.minY + 4), withAttributes: chipAttributes)
    }

    private func drawFormattingBar(in card: CGRect) {
        let barRect = CGRect(x: card.minX + 18, y: card.minY + 178, width: card.width - 36, height: 30)
        let bar = NSBezierPath(roundedRect: barRect, xRadius: 8, yRadius: 8)
        NSColor(calibratedWhite: 0.97, alpha: 1).setFill()
        bar.fill()
        NSColor.black.withAlphaComponent(0.06).setStroke()
        bar.lineWidth = 1
        bar.stroke()

        let pillAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.28, alpha: 1),
        ]
        let pills: [(String, CGFloat)] = [
            ("Helvetica", 18),
            ("Regular", 104),
            ("12", 176),
            ("■", 222),
            ("B", 274),
            ("I", 292),
            ("U", 309),
            ("S", 326),
            ("≡", 360),
            ("☰", 385),
        ]

        for pill in pills {
            NSString(string: pill.0)
                .draw(at: CGPoint(x: card.minX + pill.1, y: card.minY + 187), withAttributes: pillAttrs)
        }
    }

    private func drawEditorHints(in card: CGRect) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor(calibratedWhite: 0.75, alpha: 1),
        ]

        NSString(string: "Draft body area")
            .draw(at: CGPoint(x: card.midX - 40, y: card.maxY - 72), withAttributes: attrs)
    }

    private func drawSendButton(in card: CGRect) {
        let buttonRect = CGRect(x: card.maxX - 58, y: card.minY + 14, width: 30, height: 30)
        let button = NSBezierPath(ovalIn: buttonRect)
        NSColor(calibratedRed: 0.12, green: 0.57, blue: 0.98, alpha: 1).setFill()
        button.fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 16, weight: .bold),
            .foregroundColor: NSColor.white,
        ]
        NSString(string: "↑").draw(
            at: CGPoint(x: buttonRect.minX + 9, y: buttonRect.minY + 4),
            withAttributes: attrs
        )
    }
}
