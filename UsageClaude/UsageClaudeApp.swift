import SwiftUI

@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel, openSettings: { openWindow(id: "settings") })
        } label: {
            MenuBarIcon(
                percentage: viewModel.menuBarPercentage,
                isDanger: viewModel.isDanger
            )
        }
        .menuBarExtraStyle(.window)
        .onAppear {
            viewModel.start()
        }

        Window("UsageClaude Settings", id: "settings") {
            SettingsView(viewModel: viewModel)
        }
        .windowResizability(.contentSize)
    }
}
