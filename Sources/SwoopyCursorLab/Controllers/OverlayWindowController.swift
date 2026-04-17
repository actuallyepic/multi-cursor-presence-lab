import AppKit

struct CursorPresentation {
    let id: String
    let screenPoint: CGPoint
    let angle: CGFloat
    let style: CursorVisualStyle
    let labelText: String
}

struct CursorTrailPresentation {
    let id: String
    let color: NSColor
    let histories: [[CGPoint]]
}

struct OverlayPresentation {
    let cursors: [CursorPresentation]
    let trails: [CursorTrailPresentation]
}

@MainActor
final class OverlayWindowController {
    private(set) var screen: NSScreen
    let window: NSWindow
    let overlayView: OverlaySurfaceView

    init(screen: NSScreen) {
        self.screen = screen
        window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        overlayView = OverlaySurfaceView(frame: NSRect(origin: .zero, size: screen.frame.size))

        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .transient]

        overlayView.autoresizingMask = [.width, .height]
        window.contentView = overlayView
    }

    func updateScreen(_ screen: NSScreen) {
        self.screen = screen
        window.setFrame(screen.frame, display: true)
        overlayView.frame = NSRect(origin: .zero, size: screen.frame.size)
    }

    func setPresentation(_ presentation: OverlayPresentation?) {
        overlayView.presentation = presentation
        if presentation != nil {
            window.orderFrontRegardless()
        } else {
            window.orderOut(nil)
        }
    }

    func teardown() {
        window.orderOut(nil)
    }
}

@MainActor
final class OverlaySurfaceView: NSView {
    var presentation: OverlayPresentation? {
        didSet {
            applyCursorPresentation()
            needsDisplay = true
        }
    }

    override var isFlipped: Bool { true }

    private var cursorViews: [String: SwoopyCursorView] = [:]

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let presentation else { return }
        NSGraphicsContext.current?.cgContext.setAllowsAntialiasing(true)

        for trail in presentation.trails {
            drawRibbons(from: trail.histories, color: trail.color)
        }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func applyCursorPresentation() {
        guard let presentation else {
            cursorViews.values.forEach { $0.isHidden = true }
            return
        }

        let activeIDs = Set(presentation.cursors.map(\.id))
        for (id, view) in cursorViews where !activeIDs.contains(id) {
            view.removeFromSuperview()
            cursorViews.removeValue(forKey: id)
        }

        for cursor in presentation.cursors {
            let view = cursorViews[cursor.id] ?? makeCursorView(id: cursor.id)
            guard let localPoint = localPoint(fromScreenPoint: cursor.screenPoint) else {
                view.isHidden = true
                continue
            }
            view.style = cursor.style
            view.labelText = cursor.labelText
            view.headAngle = cursor.angle
            view.isPressed = false
            view.setTipAnchor(localPoint)
            view.isHidden = false
        }
    }

    private func drawRibbons(from histories: [[CGPoint]], color: NSColor) {
        for (index, history) in histories.enumerated() {
            let localPoints = history.compactMap(localPoint(fromScreenPoint:))
            guard localPoints.count > 1 else { continue }

            let path = smoothPath(points: localPoints)
            let alpha = max(0.035, 0.22 - CGFloat(index) * 0.030)
            let width = max(0.8, 1.55 - CGFloat(index) * 0.12)
            let strokeColor = index.isMultiple(of: 2)
                ? NSColor.white.withAlphaComponent(alpha * 0.85)
                : color.withAlphaComponent(alpha)

            strokeColor.setStroke()
            path.lineWidth = width
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
        }
    }

    private func makeCursorView(id: String) -> SwoopyCursorView {
        let view = SwoopyCursorView()
        view.isHidden = true
        addSubview(view)
        cursorViews[id] = view
        return view
    }

    private func localPoint(fromScreenPoint point: CGPoint) -> CGPoint? {
        guard let window else { return nil }
        let windowPoint = window.convertPoint(fromScreen: point)
        return convert(windowPoint, from: nil)
    }

    private func smoothPath(points: [CGPoint]) -> NSBezierPath {
        let path = NSBezierPath()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }

        if points.count == 2 {
            path.line(to: points[1])
            return path
        }

        for index in 0..<(points.count - 1) {
            let p0 = index > 0 ? points[index - 1] : points[index]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = index + 2 < points.count ? points[index + 2] : p2

            let control1 = CGPoint(
                x: p1.x + (p2.x - p0.x) / 6,
                y: p1.y + (p2.y - p0.y) / 6
            )
            let control2 = CGPoint(
                x: p2.x - (p3.x - p1.x) / 6,
                y: p2.y - (p3.y - p1.y) / 6
            )
            path.curve(to: p2, controlPoint1: control1, controlPoint2: control2)
        }

        return path
    }
}
