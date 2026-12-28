import SwiftUI

@available(iOS 16.0, *)
struct LCDPEntryButton: View {
    @ObservedObject var controller: LCDPController

    var body: some View {
        Button {
            controller.openSettings()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.blue)
                Text("Dock 与星点")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.primary)
                Spacer(minLength: 4)
                Text(controller.items.isEmpty ? "已加载" : "\(controller.items.count) 个任务")
                    .font(.system(size: 12))
                    .foregroundColor(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(Color.blue.opacity(0.28), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("lcdock.plugin.entry")
    }
}
