import SwiftUI

/// Stand-in for a screen that a later milestone builds.
struct PlaceholderScreen: View {
    let title: String
    let systemImage: String
    let milestone: String

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Image(systemName: systemImage)
                .font(.system(size: 44, weight: .regular))
                .foregroundStyle(Theme.textSecondary)
            Text(title)
                .font(Typography.screenTitle)
                .foregroundStyle(Theme.textPrimary)
            Text("Coming in \(milestone)")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, Theme.Space.m)
                .padding(.vertical, Theme.Space.s)
                .background(Theme.surface, in: Capsule())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

#Preview {
    PlaceholderScreen(title: "History", systemImage: "list.bullet", milestone: "M5")
}
