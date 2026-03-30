import SwiftUI

struct MenuBarIcon: View {
    let percentage: Int
    let isDanger: Bool
    private let size: CGFloat = 18

    var body: some View {
        ZStack {
            Circle()
                .stroke(isDanger ? Color.red : Color.gray, lineWidth: 1.5)
                .frame(width: size, height: size)
            Text("\(percentage)%")
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundColor(isDanger ? .red : .primary)
        }
    }
}
