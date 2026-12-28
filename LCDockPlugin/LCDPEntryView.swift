import SwiftUI

@available(iOS 16.0, *)
struct LCDPEntryButton: View {
    @ObservedObject var controller: LCDPController

    var body: some View {
        Button {
            controller.openSettings()
        } label: {
            HStack(spacing: 10) {
                Text("Dock 与星点")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.primary)
                Spacer(minLength: 4)
                Text("已加载 · \(controller.items.count) 任务")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color(uiColor: .tertiaryLabel))
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("lcdock.plugin.entry")
    }
}
