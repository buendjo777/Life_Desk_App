import SwiftUI

/// The entry point. `--render-snapshots <dir>` draws every chapter to PNG and exits; `--render-icon <dir>`
/// writes the icon set; `--render-card <file>` draws the picture a shared link shows; `--ask <text>` prints what "Ask the story" answers; `--web-theme` prints the colours for the web page; otherwise the app starts.
@main
enum Main {
    static func main() {
        let arguments = CommandLine.arguments
        if let flag = arguments.firstIndex(of: "--render-snapshots"), arguments.count > flag + 1 {
            MainActor.assumeIsolated { Snapshots.run(directory: arguments[flag + 1]) }
            return
        }
        if let flag = arguments.firstIndex(of: "--render-icon"), arguments.count > flag + 1 {
            MainActor.assumeIsolated { Snapshots.icon(directory: arguments[flag + 1]) }
            return
        }
        if let flag = arguments.firstIndex(of: "--render-card"), arguments.count > flag + 1 {
            MainActor.assumeIsolated { Snapshots.card(file: arguments[flag + 1]) }
            return
        }
        if let flag = arguments.firstIndex(of: "--ask"), arguments.count > flag + 1 {
            Task { await Advisor.run(arguments[flag + 1]); exit(0) }
            RunLoop.main.run()
            return
        }
        if arguments.contains("--web-theme") {
            MainActor.assumeIsolated { WebTheme.run() }
            return
        }
        AboutApp.main()
    }
}
