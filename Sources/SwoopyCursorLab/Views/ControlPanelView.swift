import SwiftUI

struct ControlPanelView: View {
    @ObservedObject var model: SwoopyCursorLabModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                layoutSection
                rosterSection
                displaysSection
                telemetrySection
                Spacer(minLength: 0)
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Multi Cursor Presence Lab")
                .font(.largeTitle.weight(.semibold))
            Text("A colored, labeled cursor presence experiment. Each cursor keeps its own name pill and color, then swoops through layout changes with a fading trail and a small cursor-only dangle.")
                .foregroundStyle(.secondary)
        }
    }

    private var layoutSection: some View {
        GroupBox("Layout") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button("Line Up") { model.lineUpVisibleCursors() }
                    Button("Center Stack") { model.centerStackVisibleCursors() }
                    Button("Scatter") { model.scatterVisibleCursors() }
                    Button("Randomize Colors") { model.randomizeColors() }
                }
                .buttonStyle(.borderedProminent)

                Text("Tip: edit the names and colors below, then use the layout buttons to make the visible cursors swoop into new formations.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var rosterSection: some View {
        GroupBox("Cursor Roster") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach($model.cursors) { $profile in
                    CursorRow(
                        profile: $profile,
                        palette: SwoopyCursorLabModel.paletteOptions,
                        onChange: { model.refreshPresentation() },
                        onScatter: { model.scatterCursor(profile.id) },
                        onCenter: { model.centerCursor(profile.id) }
                    )
                }
            }
        }
    }

    private var displaysSection: some View {
        GroupBox("Displays") {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.screens) { screen in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(screen.name)
                            Spacer()
                            Text(screen.scale)
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(.body, design: .monospaced))

                        Text(screen.frameDescription)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    if screen.id != model.screens.last?.id {
                        Divider()
                    }
                }
            }
        }
    }

    private var telemetrySection: some View {
        GroupBox("Telemetry") {
            VStack(alignment: .leading, spacing: 10) {
                MetricRow(label: "Status", value: model.status)
                MetricRow(label: "Active Screen", value: model.activeScreenDescription)
            }
        }
    }
}

private struct CursorRow: View {
    @Binding var profile: SwoopyCursorLabModel.CursorProfile
    let palette: [String]
    let onChange: () -> Void
    let onScatter: () -> Void
    let onCenter: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Toggle("", isOn: binding(\.isVisible))
                    .labelsHidden()
                ColorSwatch(hex: profile.colorHex)
                TextField("Name", text: binding(\.name))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 160)
                Picker("Color", selection: binding(\.colorHex)) {
                    ForEach(palette, id: \.self) { hex in
                        Text(hex).tag(hex)
                    }
                }
                .frame(width: 130)
                Spacer()
                Button("Center", action: onCenter)
                Button("Random Spot", action: onScatter)
            }
        }
        .padding(.vertical, 4)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<SwoopyCursorLabModel.CursorProfile, T>) -> Binding<T> {
        Binding(
            get: { profile[keyPath: keyPath] },
            set: { newValue in
                profile[keyPath: keyPath] = newValue
                onChange()
            }
        )
    }
}

private struct ColorSwatch: View {
    let hex: String

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Color(nsColor: NSColor.presenceCursorColor(hex: hex)))
            .frame(width: 20, height: 20)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.7), lineWidth: 1))
            .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
    }
}

private struct MetricRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(label)
                .frame(width: 130, alignment: .leading)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.body, design: .monospaced))
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}
