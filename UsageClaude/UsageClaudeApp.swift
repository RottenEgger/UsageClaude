import SwiftUI

@main
struct UsageClaudeApp: App {
    @State private var viewModel = UsageViewModel()

    var body: some Scene {
        MenuBarExtra {
            PopoverView(viewModel: viewModel)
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
    }
}
