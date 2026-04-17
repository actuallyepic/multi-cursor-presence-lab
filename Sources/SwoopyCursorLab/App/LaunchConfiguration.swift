import Foundation

struct LaunchConfiguration {
    let scatterOnLaunch: Bool

    static func fromProcessInfo(_ processInfo: ProcessInfo = .processInfo) -> LaunchConfiguration {
        var configuration = LaunchConfiguration(scatterOnLaunch: false)

        for argument in processInfo.arguments.dropFirst() {
            switch argument {
            case "--scatter", "--scatter-on-launch":
                configuration = configuration.with(scatterOnLaunch: true)
            case "--line-up":
                configuration = configuration.with(scatterOnLaunch: false)
            default:
                continue
            }
        }

        return configuration
    }

    private func with(scatterOnLaunch: Bool? = nil) -> LaunchConfiguration {
        LaunchConfiguration(scatterOnLaunch: scatterOnLaunch ?? self.scatterOnLaunch)
    }
}
