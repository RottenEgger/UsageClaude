import SwiftUI

@main
struct UsageClaudeApp: App {
    var body: some Scene {
        MenuBarExtra {
            Text("UsageClaude — Loading...")
                .padding()
        } label: {
            Text("--")
                .font(.system(size: 12, weight: .medium, design: .monospaced))
        }
    }
}
