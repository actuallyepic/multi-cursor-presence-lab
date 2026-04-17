import SwiftUI

@main
struct SwoopyCursorLabApp: App {
    @StateObject private var model: SwoopyCursorLabModel

    init() {
        _model = StateObject(
            wrappedValue: SwoopyCursorLabModel(
                launchConfiguration: LaunchConfiguration.fromProcessInfo()
            )
        )
    }

    var body: some Scene {
        WindowGroup("Multi Cursor Presence Lab") {
            ControlPanelView(model: model)
                .frame(minWidth: 700, minHeight: 760)
                .task {
                    model.startIfNeeded()
                }
        }
    }
}
