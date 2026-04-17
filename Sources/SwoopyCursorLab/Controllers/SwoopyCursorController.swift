import AppKit
import QuartzCore

@MainActor
final class SwoopyCursorController: NSObject {
    private struct PlannedMotion {
        let startedAt: TimeInterval
        let duration: TimeInterval
        let start: CGPoint
        let control1: CGPoint
        let control2: CGPoint
        let end: CGPoint

        func progress(at now: TimeInterval) -> CGFloat {
            guard duration > 0 else { return 1 }
            return min(max(CGFloat((now - startedAt) / duration), 0), 1)
        }

        func easedProgress(at now: TimeInterval) -> CGFloat {
            let t = progress(at: now)
            if t < 0.5 {
                return 4 * t * t * t
            }
            let remainder = -2 * t + 2
            return 1 - (remainder * remainder * remainder) / 2
        }

        func samplePoint(at now: TimeInterval) -> CGPoint {
            cubicBezier(start, control1, control2, end, t: easedProgress(at: now))
        }

        func sampleTangent(at now: TimeInterval) -> CGVector {
            cubicBezierDerivative(start, control1, control2, end, t: easedProgress(at: now))
                .normalizedOrFallback(.init(dx: 1, dy: 0))
        }

        func isFinished(at now: TimeInterval) -> Bool {
            progress(at: now) >= 1
        }
    }

    private struct SpringPoint {
        var position: CGPoint
        var velocity: CGVector = .zero

        mutating func step(toward target: CGPoint, stiffness: CGFloat, damping: CGFloat, dt: CGFloat) {
            let displacement = target - position
            let acceleration = CGVector(
                dx: displacement.dx * stiffness - velocity.dx * damping,
                dy: displacement.dy * stiffness - velocity.dy * damping
            )
            velocity.dx += acceleration.dx * dt
            velocity.dy += acceleration.dy * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
        }
    }

    private struct CursorMotionState {
        let id: UUID
        var anchorPoint: CGPoint
        var lastAnchorSample: CGPoint
        var lastPathDirection: CGVector
        var lastBendSign: CGFloat
        var velocity: CGVector
        var tilt: CGFloat
        var tiltVelocity: CGFloat
        var idlePhase: CGFloat
        var springs: [SpringPoint]
        var ribbonHistories: [[CGPoint]]
        var currentMotion: PlannedMotion?

        var renderPoint: CGPoint {
            springs.first?.position ?? anchorPoint
        }
    }

    private let ribbonHistoryLimit = 34
    private let springChainLength = 5

    private let model: SwoopyCursorLabModel
    private var overlaysByScreenID: [String: OverlayWindowController] = [:]
    private var screenChangeObservation: NSObjectProtocol?
    private var displayLink: CADisplayLink?
    private var displayLinkProxy: SwoopyDisplayLinkProxy?
    private var cursorStates: [UUID: CursorMotionState] = [:]
    private var lastTimestamp: TimeInterval?

    init(model: SwoopyCursorLabModel) {
        self.model = model
        super.init()
    }

    func start(scatterOnLaunch: Bool) {
        rebuildOverlays()
        observeScreens()
        startDisplayLink()
        seedMissingCursorStates()

        if scatterOnLaunch {
            scatterVisibleCursors()
        } else {
            lineUpVisibleCursors()
        }

        model.setStatus("Multi-cursor presence lab ready")
        refreshPresentation()
    }

    func controlValuesChanged() {
        seedMissingCursorStates()
        refreshPresentation()
    }

    func lineUpVisibleCursors() {
        let screen = activeScreen()
        let visible = screen.visibleFrame.insetBy(dx: 120, dy: 100)
        let profiles = visibleProfiles
        guard !profiles.isEmpty else { return }

        let spacing = min(220, visible.width / CGFloat(profiles.count + 1))
        let startX = visible.minX + spacing
        let y = visible.minY + 160
        let positions = Dictionary(uniqueKeysWithValues: profiles.enumerated().map { index, profile in
            (
                profile.id,
                CGPoint(x: startX + CGFloat(index) * spacing, y: y)
            )
        })

        animateVisibleCursors(to: positions, status: "Lined up visible cursors")
    }

    func centerStackVisibleCursors() {
        let center = CGPoint(x: activeScreen().visibleFrame.midX, y: activeScreen().visibleFrame.midY)
        let positions = Dictionary(uniqueKeysWithValues: visibleProfiles.enumerated().map { index, profile in
            (
                profile.id,
                CGPoint(
                    x: center.x + CGFloat(index) * 34,
                    y: center.y - CGFloat(index) * 26
                )
            )
        })

        animateVisibleCursors(to: positions, status: "Stacked visible cursors near the center")
    }

    func scatterVisibleCursors() {
        let screen = activeScreen()
        let visible = screen.visibleFrame.insetBy(dx: 140, dy: 120)
        let positions = Dictionary(uniqueKeysWithValues: visibleProfiles.map { profile in
            (
                profile.id,
                CGPoint(
                    x: CGFloat.random(in: visible.minX...visible.maxX),
                    y: CGFloat.random(in: visible.minY...visible.maxY)
                )
            )
        })

        animateVisibleCursors(to: positions, status: "Scattered visible cursors")
    }

    func scatterCursor(_ id: UUID) {
        let screen = activeScreen()
        let visible = screen.visibleFrame.insetBy(dx: 140, dy: 120)
        animateCursor(
            id,
            to: CGPoint(
                x: CGFloat.random(in: visible.minX...visible.maxX),
                y: CGFloat.random(in: visible.minY...visible.maxY)
            ),
            status: "Moved one cursor to a random spot"
        )
    }

    func centerCursor(_ id: UUID) {
        let center = CGPoint(x: activeScreen().visibleFrame.midX, y: activeScreen().visibleFrame.midY)
        animateCursor(id, to: center, status: "Centered one cursor")
    }

    fileprivate func displayLinkTick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = CGFloat(min(max(now - (lastTimestamp ?? now), 1.0 / 240.0), 1.0 / 24.0))
        lastTimestamp = now

        stepMotions(now: now)
        stepSprings(dt: dt)
        stepCursorTilt(now: now, dt: dt)
        refreshPresentation()
    }

    private var visibleProfiles: [SwoopyCursorLabModel.CursorProfile] {
        model.cursors.filter(\.isVisible)
    }

    private func animateVisibleCursors(to positions: [UUID: CGPoint], status: String) {
        seedMissingCursorStates()
        let profiles = visibleProfiles.filter { positions[$0.id] != nil }
        guard !profiles.isEmpty else { return }

        for (index, profile) in profiles.enumerated() {
            guard let target = positions[profile.id] else { continue }
            let delay = Double(index) * 0.045
            animateCursor(profile.id, to: target, status: status, delay: delay, deferRefresh: true)
        }

        model.setStatus(status)
        refreshPresentation()
    }

    private func animateCursor(
        _ id: UUID,
        to point: CGPoint,
        status: String,
        delay: TimeInterval = 0,
        deferRefresh: Bool = false
    ) {
        seedMissingCursorStates()
        guard var state = cursorStates[id] else { return }

        let distance = max((point - state.anchorPoint).length, 0.001)
        if distance < 2 {
            state.anchorPoint = point
            state.currentMotion = nil
            cursorStates[id] = state
            if !deferRefresh {
                model.setStatus(status)
                refreshPresentation()
            }
            return
        }

        let duration = motionDuration(for: distance)
        state.currentMotion = planMotion(for: state, to: point, duration: duration, delay: delay)
        cursorStates[id] = state

        if !deferRefresh {
            model.setStatus(status)
            refreshPresentation()
        }
    }

    private func seedMissingCursorStates() {
        let screen = activeScreen()
        let visible = screen.visibleFrame.insetBy(dx: 160, dy: 130)

        for (index, profile) in model.cursors.enumerated() where cursorStates[profile.id] == nil {
            let point = CGPoint(
                x: visible.minX + 120 + CGFloat(index) * 90,
                y: visible.midY + CGFloat(index.isMultiple(of: 2) ? 1 : -1) * 50
            )
            cursorStates[profile.id] = makeCursorState(id: profile.id, point: point)
        }

        let activeIDs = Set(model.cursors.map(\.id))
        for id in cursorStates.keys where !activeIDs.contains(id) {
            cursorStates.removeValue(forKey: id)
        }
    }

    private func makeCursorState(id: UUID, point: CGPoint) -> CursorMotionState {
        let springs = Array(repeating: SpringPoint(position: point), count: springChainLength)
        let histories = Array(repeating: Array(repeating: point, count: 2), count: springChainLength)
        let phaseSeed = id.uuidString.unicodeScalars.reduce(0) { partialResult, scalar in
            partialResult + Int(scalar.value)
        }

        return CursorMotionState(
            id: id,
            anchorPoint: point,
            lastAnchorSample: point,
            lastPathDirection: CGVector(dx: 1, dy: 0),
            lastBendSign: phaseSeed.isMultiple(of: 2) ? 1 : -1,
            velocity: .zero,
            tilt: 0,
            tiltVelocity: 0,
            idlePhase: CGFloat(phaseSeed % 360) * .pi / 180,
            springs: springs,
            ribbonHistories: histories,
            currentMotion: nil
        )
    }

    private func motionDuration(for distance: CGFloat) -> TimeInterval {
        let base = 0.66
        let factor = max(0.42, min(1.48, Double(distance / 440)))
        return max(0.24, base * factor)
    }

    private func planMotion(
        for state: CursorMotionState,
        to end: CGPoint,
        duration: TimeInterval,
        delay: TimeInterval
    ) -> PlannedMotion {
        let start = state.anchorPoint
        let delta = end - start
        let distance = max(delta.length, 1)
        let baseDirection = delta.normalizedOrFallback(.init(dx: 1, dy: 0))
        let previousDirection = state.lastPathDirection.normalizedOrFallback(baseDirection)
        let entryDirection = mix(baseDirection, previousDirection, weight: 0.42)
            .normalizedOrFallback(baseDirection)

        let cross = previousDirection.cross(baseDirection)
        let bendSign: CGFloat
        if abs(cross) > 0.08 {
            bendSign = cross >= 0 ? 1 : -1
        } else {
            bendSign = preferredBendSign(from: start, to: end, previous: state.lastBendSign)
        }

        let straightness = smoothstep(50, 360, distance)
        let bendMagnitude = distance * 0.28 * straightness
        let normal = baseDirection.perpendicular * bendSign
        let bendVector = normal * bendMagnitude

        let startLength = distance * 0.28
        let endLength = distance * 0.24
        let flow: CGFloat = 0.58

        let control1 = start + entryDirection * startLength + bendVector * (1 - flow)
        let control2 = end - baseDirection * endLength + bendVector * flow

        return PlannedMotion(
            startedAt: CACurrentMediaTime() + delay,
            duration: max(duration, 0.001),
            start: start,
            control1: control1,
            control2: control2,
            end: end
        )
    }

    private func preferredBendSign(from start: CGPoint, to end: CGPoint, previous: CGFloat) -> CGFloat {
        let seed = sin(start.x * 0.013 + end.y * 0.007 + start.y * 0.005)
        let fallback: CGFloat = seed >= 0 ? 1 : -1
        return abs(seed) < 0.08 ? -previous : fallback
    }

    private func stepMotions(now: TimeInterval) {
        for id in cursorStates.keys {
            guard var state = cursorStates[id], let motion = state.currentMotion else { continue }

            state.anchorPoint = motion.samplePoint(at: now)
            state.lastPathDirection = motion.sampleTangent(at: now)

            if motion.isFinished(at: now) {
                state.anchorPoint = motion.end
                state.lastPathDirection = motion.sampleTangent(at: now)
                state.currentMotion = nil
            }

            cursorStates[id] = state
        }
    }

    private func stepSprings(dt: CGFloat) {
        for id in cursorStates.keys {
            guard var state = cursorStates[id] else { continue }

            let baseStiffness: CGFloat = 248
            let baseDamping: CGFloat = 22

            var target = state.anchorPoint
            for index in state.springs.indices {
                let stiffness = baseStiffness * pow(0.84, CGFloat(index))
                let damping = baseDamping + CGFloat(index) * 1.6
                state.springs[index].step(toward: target, stiffness: stiffness, damping: damping, dt: dt)
                target = state.springs[index].position

                state.ribbonHistories[index].append(state.springs[index].position)
                if state.ribbonHistories[index].count > ribbonHistoryLimit {
                    state.ribbonHistories[index].removeFirst(state.ribbonHistories[index].count - ribbonHistoryLimit)
                }
            }

            cursorStates[id] = state
        }
    }

    private func stepCursorTilt(now: TimeInterval, dt: CGFloat) {
        let clampedDt = max(dt, 1.0 / 240.0)

        for id in cursorStates.keys {
            guard var state = cursorStates[id] else { continue }

            state.velocity = CGVector(
                dx: (state.anchorPoint.x - state.lastAnchorSample.x) / clampedDt,
                dy: (state.anchorPoint.y - state.lastAnchorSample.y) / clampedDt
            )
            state.lastAnchorSample = state.anchorPoint

            let lag = state.anchorPoint - state.renderPoint
            let speedWeight = smoothstep(16, 620, state.velocity.length)
            let idleWeight = 1 - smoothstep(40, 240, state.velocity.length)
            let idleAmplitude: CGFloat = state.currentMotion == nil ? 0.012 : 0.004

            let target = clamp(
                (-state.velocity.dx * 0.00010 + state.velocity.dy * 0.00005) * speedWeight
                    + (-lag.dx * 0.00015 + lag.dy * 0.00006)
                    + sin(CGFloat(now) * 1.9 + state.idlePhase) * idleAmplitude * idleWeight,
                lower: -0.22,
                upper: 0.18
            )

            stepAngularSpring(
                angle: &state.tilt,
                velocity: &state.tiltVelocity,
                target: target,
                stiffness: 54,
                damping: 12,
                dt: clampedDt
            )

            cursorStates[id] = state
        }
    }

    private func refreshPresentation() {
        let screens = NSScreen.screens
        model.updateScreens(screens)

        for screen in screens {
            let visibleRect = screen.frame.insetBy(dx: -120, dy: -120)

            let cursors = visibleProfiles.compactMap { profile -> CursorPresentation? in
                guard let state = cursorStates[profile.id] else { return nil }
                let point = state.renderPoint
                guard screen.frame.contains(point) else { return nil }

                return CursorPresentation(
                    id: profile.id.uuidString,
                    screenPoint: point,
                    angle: state.tilt,
                    style: .presence(hex: profile.colorHex),
                    labelText: profile.name
                )
            }

            let trails = visibleProfiles.compactMap { profile -> CursorTrailPresentation? in
                guard let state = cursorStates[profile.id] else { return nil }
                let histories = state.ribbonHistories.map { history in
                    history.filter { visibleRect.contains($0) }
                }
                guard histories.contains(where: { $0.count > 1 }) else { return nil }

                return CursorTrailPresentation(
                    id: profile.id.uuidString,
                    color: NSColor.presenceCursorColor(hex: profile.colorHex),
                    histories: histories
                )
            }

            overlaysByScreenID[screen.swoopyID]?.setPresentation(
                cursors.isEmpty && trails.isEmpty
                    ? nil
                    : OverlayPresentation(cursors: cursors, trails: trails)
            )
        }

        model.updateTelemetry(activeScreenName: activeScreen().localizedName)
    }

    private func activeScreen() -> NSScreen {
        NSScreen.main ?? NSScreen.screens.first!
    }

    private func rebuildOverlays() {
        let activeIDs = Set(NSScreen.screens.map(\.swoopyID))

        for screen in NSScreen.screens {
            if let existing = overlaysByScreenID[screen.swoopyID] {
                existing.updateScreen(screen)
            } else {
                overlaysByScreenID[screen.swoopyID] = OverlayWindowController(screen: screen)
            }
        }

        for (id, controller) in overlaysByScreenID where !activeIDs.contains(id) {
            controller.teardown()
            overlaysByScreenID.removeValue(forKey: id)
        }
    }

    private func observeScreens() {
        screenChangeObservation = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.rebuildOverlays()
                self.seedMissingCursorStates()
                self.refreshPresentation()
            }
        }
    }

    private func startDisplayLink() {
        guard displayLink == nil else { return }
        let proxy = SwoopyDisplayLinkProxy(target: self)
        let link = NSScreen.main?.displayLink(target: proxy, selector: #selector(SwoopyDisplayLinkProxy.tick(_:)))
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link?.add(to: .main, forMode: .common)
        displayLink = link
        displayLinkProxy = proxy
    }
}

@MainActor
private final class SwoopyDisplayLinkProxy: NSObject {
    weak var target: SwoopyCursorController?

    init(target: SwoopyCursorController) {
        self.target = target
    }

    @objc @MainActor func tick(_ link: CADisplayLink) {
        target?.displayLinkTick(link)
    }
}

extension NSScreen {
    var swoopyID: String {
        let frame = self.frame
        return "\(localizedName)-\(Int(frame.origin.x))x\(Int(frame.origin.y))-\(Int(frame.width))x\(Int(frame.height))"
    }
}

private func cubicBezier(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, t: CGFloat) -> CGPoint {
    let oneMinusT = 1 - t
    let a = oneMinusT * oneMinusT * oneMinusT
    let b = 3 * oneMinusT * oneMinusT * t
    let c = 3 * oneMinusT * t * t
    let d = t * t * t
    return CGPoint(
        x: a * p0.x + b * p1.x + c * p2.x + d * p3.x,
        y: a * p0.y + b * p1.y + c * p2.y + d * p3.y
    )
}

private func cubicBezierDerivative(_ p0: CGPoint, _ p1: CGPoint, _ p2: CGPoint, _ p3: CGPoint, t: CGFloat) -> CGVector {
    let oneMinusT = 1 - t
    let a = 3 * oneMinusT * oneMinusT
    let b = 6 * oneMinusT * t
    let c = 3 * t * t
    return CGVector(
        dx: a * (p1.x - p0.x) + b * (p2.x - p1.x) + c * (p3.x - p2.x),
        dy: a * (p1.y - p0.y) + b * (p2.y - p1.y) + c * (p3.y - p2.y)
    )
}

private func smoothstep(_ edge0: CGFloat, _ edge1: CGFloat, _ x: CGFloat) -> CGFloat {
    let t = min(max((x - edge0) / max(edge1 - edge0, 0.0001), 0), 1)
    return t * t * (3 - 2 * t)
}

private func clamp(_ value: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
    min(max(value, lower), upper)
}

private func mix(_ lhs: CGVector, _ rhs: CGVector, weight: CGFloat) -> CGVector {
    let clamped = min(max(weight, 0), 1)
    return CGVector(
        dx: lhs.dx * (1 - clamped) + rhs.dx * clamped,
        dy: lhs.dy * (1 - clamped) + rhs.dy * clamped
    )
}

private func stepAngularSpring(
    angle: inout CGFloat,
    velocity: inout CGFloat,
    target: CGFloat,
    stiffness: CGFloat,
    damping: CGFloat,
    dt: CGFloat
) {
    let acceleration = (target - angle) * stiffness - velocity * damping
    velocity += acceleration * dt
    angle += velocity * dt

    if abs(target - angle) < 0.0005 && abs(velocity) < 0.0005 {
        angle = target
        velocity = 0
    }
}

private extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGVector) -> CGPoint {
        CGPoint(x: lhs.x + rhs.dx, y: lhs.y + rhs.dy)
    }

    static func - (lhs: CGPoint, rhs: CGPoint) -> CGVector {
        CGVector(dx: lhs.x - rhs.x, dy: lhs.y - rhs.y)
    }
}

private extension CGVector {
    static let zero = CGVector(dx: 0, dy: 0)

    static func * (lhs: CGVector, rhs: CGFloat) -> CGVector {
        CGVector(dx: lhs.dx * rhs, dy: lhs.dy * rhs)
    }

    static func - (lhs: CGPoint, rhs: CGVector) -> CGPoint {
        CGPoint(x: lhs.x - rhs.dx, y: lhs.y - rhs.dy)
    }

    var length: CGFloat {
        sqrt(dx * dx + dy * dy)
    }

    var perpendicular: CGVector {
        CGVector(dx: -dy, dy: dx)
    }

    func normalizedOrFallback(_ fallback: CGVector) -> CGVector {
        let magnitude = length
        guard magnitude > 0.0001 else { return fallback }
        return CGVector(dx: dx / magnitude, dy: dy / magnitude)
    }

    func cross(_ other: CGVector) -> CGFloat {
        dx * other.dy - dy * other.dx
    }
}
