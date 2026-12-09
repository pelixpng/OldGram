import SwiftUI

struct DaySeparatorView: View {
    let label: DayLabel

    var body: some View {
        HStack {
            Spacer()
            Text(label.label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Color.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                // OldGram: no liquid glass: a flat translucent grey pill.
                .background(Color.white.opacity(0.16), in: Capsule())
            Spacer()
        }
        .padding(.vertical, 2)
        .accessibilityIdentifier("day.\(label.key)")
    }
}
