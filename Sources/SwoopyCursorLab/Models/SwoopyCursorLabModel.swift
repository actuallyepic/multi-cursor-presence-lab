import AppKit
import Combine

@MainActor
final class SwoopyCursorLabModel: ObservableObject {
    struct ScreenSummary: Identifiable {
        let id: String
        let index: Int
        let name: String
        let scale: String
        let frameDescription: String
    }

    struct CursorProfile: Identifiable, Equatable {
        let id: UUID
        var name: String
        var colorHex: String
        var isVisible: Bool
    }

    static let paletteOptions = [
        "#E5233B",
        "#D4500A",
        "#A87200",
        "#7E8B00",
        "#2D9928",
        "#009C6D",
        "#0095A1",
        "#6B6FE8",
        "#B74FD5",
        "#E02E85",
    ]

    @Published private(set) var screens: [ScreenSummary] = []
    @Published private(set) var status = "Waiting to start"
    @Published private(set) var activeScreenDescription = "-"
    @Published var cursors: [CursorProfile]

    private let launchConfiguration: LaunchConfiguration
    private var controller: SwoopyCursorController?

    init(launchConfiguration: LaunchConfiguration = .fromProcessInfo()) {
        self.launchConfiguration = launchConfiguration
        cursors = [
            CursorProfile(id: UUID(), name: "Anu", colorHex: "#E5233B", isVisible: true),
            CursorProfile(id: UUID(), name: "Phil", colorHex: "#0095A1", isVisible: true),
            CursorProfile(id: UUID(), name: "Alex", colorHex: "#6B6FE8", isVisible: true),
            CursorProfile(id: UUID(), name: "Sam", colorHex: "#2D9928", isVisible: true),
        ]
    }

    func startIfNeeded() {
        guard controller == nil else { return }
        let controller = SwoopyCursorController(model: self)
        self.controller = controller
        controller.start(scatterOnLaunch: launchConfiguration.scatterOnLaunch)
    }

    func refreshPresentation() {
        controller?.controlValuesChanged()
    }

    func lineUpVisibleCursors() {
        controller?.lineUpVisibleCursors()
    }

    func centerStackVisibleCursors() {
        controller?.centerStackVisibleCursors()
    }

    func scatterVisibleCursors() {
        controller?.scatterVisibleCursors()
    }

    func scatterCursor(_ id: UUID) {
        controller?.scatterCursor(id)
    }

    func centerCursor(_ id: UUID) {
        controller?.centerCursor(id)
    }

    func randomizeColors() {
        var nextColors = Self.paletteOptions.shuffled()
        if nextColors.count < cursors.count {
            nextColors = Array(repeating: Self.paletteOptions.first ?? "#6B6FE8", count: cursors.count)
        }
        for index in cursors.indices {
            cursors[index].colorHex = nextColors[index % nextColors.count]
        }
        refreshPresentation()
    }

    func updateScreens(_ screens: [NSScreen]) {
        self.screens = screens.enumerated().map { index, screen in
            ScreenSummary(
                id: screen.swoopyID,
                index: index,
                name: screen.localizedName,
                scale: String(format: "%.1fx", screen.backingScaleFactor),
                frameDescription: String(
                    format: "x: %.0f  y: %.0f  w: %.0f  h: %.0f",
                    screen.frame.origin.x,
                    screen.frame.origin.y,
                    screen.frame.size.width,
                    screen.frame.size.height
                )
            )
        }
    }

    func updateTelemetry(activeScreenName: String) {
        activeScreenDescription = activeScreenName
    }

    func setStatus(_ value: String) {
        status = value
    }
}
