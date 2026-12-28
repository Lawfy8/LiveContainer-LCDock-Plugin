//
//  LCDPSettingsView.swift
//  LiveContainerSwiftUI
//
//  The only entry point for Dock settings: LiveContainer → Settings →
//  "Dock 与星点". Nothing in this file is referenced by the guest app UI or
//  by LCFloatingMenu.
//

import SwiftUI
import UIKit

@available(iOS 16.0, *)
struct LCDPSettingsView: View {
    var onClose: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @StateObject private var settings = LCDPPreferences.shared
    @State private var previewExpanded = true
    @State private var showHelp = false

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                LCDPPreviewCard(expanded: $previewExpanded)

                Text(previewExpanded
                     ? "适用于所有多任务应用，轻点预览可收起 Dock。"
                     : "适用于所有多任务应用，轻点预览可展开 Dock。")
                    .font(.system(size: 13))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                settingsCard {
                    row("外观") {
                        Picker("外观", selection: $settings.appearance) {
                            ForEach(LCDPAppearance.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 228)
                    }
                    divider
                    row("位置") {
                        Picker("位置", selection: $settings.edge) {
                            ForEach(LCDPEdge.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 228)
                    }
                    divider
                    sliderRow(settings.edge == .bottom ? "横向位置" : "侧边高度",
                              value: $settings.fraction,
                              range: 0.12...0.88,
                              label: settings.fractionLabel)
                }

                settingsCard {
                    row("星点显示") {
                        Picker("星点显示", selection: $settings.starVisibility) {
                            ForEach(LCDPStarVisibility.allCases) { item in
                                Text(item.title).tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 228)
                    }
                    divider
                    Toggle(isOn: $settings.hideInLandscape) {
                        Text("所有横屏应用都隐藏星点")
                            .font(.system(size: 17))
                            .foregroundColor(.primary)
                    }
                    .tint(.blue)
                    .padding(.vertical, 9)
                    divider
                    Toggle(isOn: $settings.rotateWideVideo) {
                        Text("全屏宽视频自动横屏")
                            .font(.system(size: 17))
                            .foregroundColor(.primary)
                    }
                    .tint(.blue)
                    .padding(.vertical, 9)
                }

                Button {
                    settings.reset()
                } label: {
                    Text("恢复默认")
                        .font(.system(size: 16, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        )
                }
                .buttonStyle(.plain)
                .foregroundColor(.blue)
                .padding(.top, 2)

                Button {
                    LCDPController.shared.restoreAllHidden()
                } label: {
                    Text("恢复已从 Dock 隐藏的应用")
                        .font(.system(size: 15, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(uiColor: .secondarySystemGroupedBackground))
                        )
                }
                .buttonStyle(.plain)
                .foregroundColor(.blue)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Dock 与星点")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("完成") {
                    if let onClose { onClose() } else { dismiss() }
                }
                .fontWeight(.semibold)
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showHelp = true
                } label: {
                    Image(systemName: "questionmark.circle")
                        .font(.system(size: 19, weight: .regular))
                }
                .accessibilityLabel("Dock 手势")
            }
        }
        .alert("Dock 手势", isPresented: $showHelp) {
            Button("好", role: .cancel) {}
        } message: {
            Text("""
            轻点星点或向内滑展开，轻点外部收起，滑动客应用时保持展开。星点隐藏时，从所选侧边的设定高度向内滑。

            待机时，两侧小点向中间靠拢，星心缓缓亮起，再回到原位。识别到游戏或全屏视频时暂停。开启低电量模式或「减弱动态效果」时，星点保持静止。

            Dock 会保留最近使用的 24 个多任务应用。轻点已停止的应用即可重新启动。

            智能隐藏会在识别到全屏视频后隐藏星点。游戏或其他播放器可以开启横屏隐藏。仅支持横屏的游戏会自行请求横屏。

            轻点或上滑星点展开，轻点外部收起，滑动客应用时保持展开。星点隐藏时，从底部中央的系统横条上方向上滑。

            绿色短条表示当前应用，绿点表示后台运行，空心点表示已停止，橙点表示正在启动或结束。
            """)
        }
    }

    private var divider: some View {
        Divider().padding(.leading, 0)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 17))
                .foregroundColor(.primary)
            Spacer(minLength: 8)
            content()
        }
        .padding(.vertical, 10)
    }

    private func sliderRow(_ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>, label: String) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 17))
                .foregroundColor(.primary)
                .frame(width: 84, alignment: .leading)
            Slider(value: value, in: range)
                .tint(.blue)
            Text(label)
                .font(.system(size: 16))
                .foregroundColor(.blue)
                .frame(width: 46, alignment: .trailing)
        }
        .padding(.vertical, 12)
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.04), lineWidth: 0.5)
        )
    }
}

// MARK: - Preview card

@available(iOS 16.0, *)
private struct LCDPPreviewCard: View {
    @Binding var expanded: Bool
    @StateObject private var settings = LCDPPreferences.shared

    private struct PreviewSample: Identifiable {
        let id: String
        let symbol: String
        let color: Color
    }

    private let samples: [PreviewSample] = [
        PreviewSample(id: "play", symbol: "play.rectangle.fill",
                      color: Color(red: 0.13, green: 0.65, blue: 0.94)),
        PreviewSample(id: "wave", symbol: "waveform",
                      color: Color(red: 0.98, green: 0.32, blue: 0.20)),
        PreviewSample(id: "book", symbol: "book.closed.fill",
                      color: Color(red: 0.18, green: 0.78, blue: 0.69)),
        PreviewSample(id: "plane", symbol: "paperplane.fill",
                      color: Color(red: 0.56, green: 0.27, blue: 0.91)),
        PreviewSample(id: "camera", symbol: "camera.fill",
                      color: Color(red: 0.98, green: 0.36, blue: 0.16))
    ]

    var body: some View {
        ZStack {
            previewBackground
            if expanded {
                expandedPreview
            } else {
                collapsedPreview
            }
        }
        .frame(height: 206)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                expanded.toggle()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(expanded ? "预览收起 Dock" : "预览展开 Dock")
        .accessibilityAddTraits(.isButton)
    }

    private var previewBackground: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.45, blue: 0.96),
                         Color(red: 0.36, green: 0.70, blue: 0.95),
                         Color(red: 0.98, green: 0.72, blue: 0.68)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            WaveShape()
                .fill(LinearGradient(colors: [Color.cyan.opacity(0.75), Color.blue.opacity(0.72)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            WaveShape()
                .fill(LinearGradient(colors: [Color(red: 0.48, green: 0.38, blue: 0.98).opacity(0.85),
                                              Color(red: 0.98, green: 0.38, blue: 0.72).opacity(0.72)],
                                     startPoint: .leading, endPoint: .trailing))
                .rotationEffect(.degrees(180))
                .scaleEffect(x: 1.15, y: 0.86, anchor: .center)
                .offset(y: 24)
        }
    }

    private var previewIcons: some View {
        ForEach(samples) { sample in
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(sample.color.gradient)
                Image(systemName: sample.symbol)
                    .font(.system(size: 21, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(width: 46, height: 46)
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color.white.opacity(0.35), lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(0.18), radius: 3, x: 0, y: 2)
        }
    }

    private var expandedPreview: some View {
        Group {
            if settings.edge == .bottom {
                HStack(spacing: 10) {
                    previewIcons
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(previewSurface(corner: 30))
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 14)
            } else {
                VStack(spacing: 10) {
                    previewIcons
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 12)
                .background(previewSurface(corner: 32))
                .frame(maxWidth: .infinity,
                       alignment: settings.edge == .left ? .leading : .trailing)
                .padding(.horizontal, 12)
            }
        }
        .transition(.scale(scale: 0.82, anchor: .center).combined(with: .opacity))
    }

    private var collapsedPreview: some View {
        ZStack {
            previewSurface(corner: 15)
                .frame(width: settings.edge == .bottom ? 70 : 30,
                       height: settings.edge == .bottom ? 30 : 70)
            Image(systemName: "sparkle")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: .cyan.opacity(0.6), radius: 4)
        }
        .frame(maxWidth: .infinity,
               alignment: settings.edge == .left ? .leading : (settings.edge == .right ? .trailing : .center))
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.horizontal, 10)
        .padding(.bottom, 18)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }

    @ViewBuilder
    private func previewSurface(corner: CGFloat) -> some View {
        if #available(iOS 26.0, *), LCDPLiquidGlass.available,
           settings.appearance == .liquidGlass {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .glassEffect(.regular, in: .rect(cornerRadius: corner))
        } else {
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: settings.appearance == .liquidGlass
                                    ? [Color.white.opacity(0.36), Color.white.opacity(0.04), Color.cyan.opacity(0.10)]
                                    : [Color.white.opacity(0.18), Color.black.opacity(0.24), Color.black.opacity(0.34)],
                                startPoint: .topLeading, endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 4)
        }
    }
}

private struct WaveShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.height * 0.42))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.height * 0.58),
                   control1: CGPoint(x: rect.width * 0.30, y: rect.height * 0.12),
                   control2: CGPoint(x: rect.width * 0.62, y: rect.height * 0.90))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}
