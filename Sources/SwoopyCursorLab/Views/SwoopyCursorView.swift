import AppKit

struct CursorVisualStyle {
    let fillColor: NSColor
    let strokeColor: NSColor
    let shadowColor: NSColor
    let shadowBlur: CGFloat
    let shadowOffset: CGSize
    let labelColor: NSColor
    let alpha: CGFloat
}

@MainActor
final class SwoopyCursorView: NSView {
    static let tipOffset = CGPoint(x: 3, y: 2)

    override var isFlipped: Bool { true }

    var style: CursorVisualStyle = .leader {
        didSet {
            label.color = style.labelColor
            label.alphaValue = style.alpha
            needsDisplay = true
        }
    }

    var labelText: String = "" {
        didSet { label.text = labelText }
    }

    var headAngle: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    var isPressed: Bool = false {
        didSet { needsDisplay = true }
    }

    private let label = CursorNameLabel()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 64))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        label.color = style.labelColor
        label.frame.origin = CGPoint(x: 15, y: 15)
        addSubview(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTipAnchor(_ anchor: CGPoint) {
        frame.origin = CGPoint(
            x: anchor.x - Self.tipOffset.x,
            y: anchor.y - Self.tipOffset.y
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let context = NSGraphicsContext.current?.cgContext else { return }

        context.saveGState()
        context.translateBy(x: Self.tipOffset.x, y: Self.tipOffset.y)
        context.rotate(by: headAngle)
        context.translateBy(x: -Self.tipOffset.x, y: -Self.tipOffset.y)
        drawArrow(in: context)
        context.restoreGState()
    }

    private func drawArrow(in context: CGContext) {
        let raw = CGMutablePath()
        raw.move(to: CGPoint(x: 0, y: 0))
        raw.addLine(to: CGPoint(x: -0.8, y: 14))
        raw.addLine(to: CGPoint(x: 2.8, y: 11.2))
        raw.addLine(to: CGPoint(x: 9.2, y: 10))
        raw.closeSubpath()

        var transform = CGAffineTransform(translationX: Self.tipOffset.x, y: Self.tipOffset.y)
            .rotated(by: -0.35)
        let arrow = raw.copy(using: &transform) ?? raw
        let fillAlpha = style.alpha * (isPressed ? 0.72 : 1)
        let strokeAlpha = min(1, fillAlpha * 1.08)

        context.saveGState()
        context.setShadow(
            offset: style.shadowOffset,
            blur: style.shadowBlur,
            color: style.shadowColor.withAlphaComponent(fillAlpha).cgColor
        )
        context.addPath(arrow)
        context.setFillColor(style.fillColor.withAlphaComponent(fillAlpha).cgColor)
        context.fillPath()
        context.restoreGState()

        context.addPath(arrow)
        context.setStrokeColor(style.strokeColor.withAlphaComponent(strokeAlpha).cgColor)
        context.setLineWidth(2.4)
        context.setLineJoin(.round)
        context.setLineCap(.round)
        context.strokePath()

        context.addPath(arrow)
        context.setFillColor(style.fillColor.withAlphaComponent(fillAlpha).cgColor)
        context.fillPath()
    }
}

@MainActor
private final class CursorNameLabel: NSView {
    private let textField = NSTextField(labelWithString: "")

    var color: NSColor = .systemBlue {
        didSet { layer?.backgroundColor = color.cgColor }
    }

    var text: String = "" {
        didSet {
            guard text != oldValue else { return }
            textField.stringValue = text
            textField.sizeToFit()
            let textSize = textField.frame.size
            let width = textSize.width + 10
            let height: CGFloat = 18
            frame.size = NSSize(width: width, height: height)
            textField.frame = NSRect(
                x: 5,
                y: (height - textSize.height) / 2,
                width: textSize.width,
                height: textSize.height
            )
            isHidden = text.isEmpty
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        layer?.shadowColor = NSColor(white: 0, alpha: 0.18).cgColor
        layer?.shadowOpacity = 1
        layer?.shadowOffset = NSSize(width: 0, height: -1)
        layer?.shadowRadius = 4

        textField.font = .systemFont(ofSize: 10, weight: .medium)
        textField.textColor = .white
        textField.backgroundColor = .clear
        textField.isBezeled = false
        textField.isEditable = false
        textField.alignment = .center
        addSubview(textField)

        isHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

extension CursorVisualStyle {
    static let leader = CursorVisualStyle(
        fillColor: NSColor(calibratedRed: 0.11, green: 0.13, blue: 0.16, alpha: 1),
        strokeColor: NSColor.white.withAlphaComponent(0.94),
        shadowColor: NSColor.black.withAlphaComponent(0.26),
        shadowBlur: 4.5,
        shadowOffset: CGSize(width: 0, height: 1),
        labelColor: NSColor(calibratedRed: 0.25, green: 0.39, blue: 0.55, alpha: 1),
        alpha: 1
    )

    static let follower = CursorVisualStyle(
        fillColor: NSColor(calibratedRed: 0.71, green: 0.78, blue: 0.88, alpha: 1),
        strokeColor: NSColor.white.withAlphaComponent(0.70),
        shadowColor: NSColor(calibratedRed: 0.66, green: 0.74, blue: 0.86, alpha: 0.22),
        shadowBlur: 12,
        shadowOffset: CGSize(width: 0, height: 2),
        labelColor: NSColor(calibratedRed: 0.55, green: 0.67, blue: 0.81, alpha: 1),
        alpha: 0.48
    )

    static func presence(hex: String) -> CursorVisualStyle {
        let color = NSColor.presenceCursorColor(hex: hex)
        return CursorVisualStyle(
            fillColor: color,
            strokeColor: NSColor.white.withAlphaComponent(0.94),
            shadowColor: NSColor.black.withAlphaComponent(0.22),
            shadowBlur: 4.5,
            shadowOffset: CGSize(width: 0, height: 1),
            labelColor: color,
            alpha: 1
        )
    }
}

extension NSColor {
    static func presenceCursorColor(hex: String) -> NSColor {
        let sanitized = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard sanitized.count == 6, let value = Int(sanitized, radix: 16) else {
            return .systemBlue
        }

        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255
        return NSColor(red: red, green: green, blue: blue, alpha: 1)
    }
}
