import SwiftUI

@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()
    @Environment(\.openWindow) private var openWindow

    init() {
        // Intentionally empty — viewModel.start() is called from PopoverView's .task modifier
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel, openSettings: {
                openWindow(id: "settings")
                NSApp.activate(ignoringOtherApps: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    NSApp.windows
                        .first { $0.identifier?.rawValue == "settings" || $0.title.contains("Settings") }?
                        .makeKeyAndOrderFront(nil)
                }
            })
        } label: {
            Image(nsImage: MenuBarIcon.image(
                percentage: viewModel.menuBarPercentage,
                weeklyPercentage: viewModel.menuBarWeeklyPercentage
            ))
        }
        .menuBarExtraStyle(.window)

        Window("UsageClaude Settings", id: "settings") {
            SettingsView(viewModel: viewModel)
        }
        .windowResizability(.contentSize)
    }
}
