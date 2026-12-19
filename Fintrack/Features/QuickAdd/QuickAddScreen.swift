import FintrackCore
import SwiftUI

/// Home tab: the Quick Add screen. M0 shows the amount header only; the
/// keypad, kinds, categories and the For selector arrive in M4.
struct QuickAddScreen: View {
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Spacer()
            Text("How much?")
                .font(Typography.caption)
                .foregroundStyle(Theme.textSecondary)
            Text(Paise.zero.formatted())
                .font(Typography.amountHero)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityIdentifier("quickAdd.amount")
            Text("Keypad coming in M4")
                .font(Typography.caption)
                .foregroundStyle(Theme.textTertiary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }
}

#Preview {
    QuickAddScreen()
}
