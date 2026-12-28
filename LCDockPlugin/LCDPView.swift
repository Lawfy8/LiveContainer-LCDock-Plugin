//
//  LCDockView.swift
//  LiveContainerSwiftUI
//
//  SwiftUI surface for the Seal-style Dock. The controller sizes the host
//  window to LCDPMetrics.frame, so this view fills exactly the Dock surface
//  (expanded bar/rail or collapsed star capsule).
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

@available(iOS 16.0, *)
struct LCDPRootView: View {
    @EnvironmentObject private var controller: LCDPController
    @EnvironmentObject private var settings: LCDPPreferences

    var body: some View {
        ZStack {
            if controller.expanded {
                LCDPExpandedView()
            } else {
                LCDPCollapsedView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .animation(.spring(response: 0.34, dampingFraction: 0.82), value: controller.expanded)
    }
}

// MARK: - Surface

@available(iOS 16.0, *)
struct LCDPSurfaceBackground: View {
    let appearance: LCDPAppearance
    let cornerRadius: CGFloat
    var compact: Bool = false

    var body: some View {
        ZStack {
            if #available(iOS 26.0, *), LCDPLiquidGlass.available,
               appearance == .liquidGlass {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.white.opacity(compact ? 0.08 : 0.06))
                    .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
            } else {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: appearance == .liquidGlass
                                ? [Color.white.opacity(compact ? 0.34 : 0.28),
                                   Color.white.opacity(0.04),
                                   Color.cyan.opacity(0.08)]
                                : [Color.white.opacity(0.18),
                                   Color.black.opacity(0.20),
                                   Color.black.opacity(0.32)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(compact ? 0.75 : 0.62),
                                     Color.white.opacity(0.12),
                                     Color.white.opacity(0.34)],
                            startPoint: .topLeading, endPoint: .bottomTrailing
                        ),
                        lineWidth: compact ? 0.8 : 1
                    )
            }
        }
        .compositingGroup()
        .shadow(color: Color.black.opacity(compact ? 0.22 : 0.28),
                radius: compact ? 8 : 14, x: 0, y: compact ? 3 : 7)
    }
}

// MARK: - Collapsed star capsule

@available(iOS 16.0, *)
struct LCDPCollapsedView: View {
    @EnvironmentObject private var controller: LCDPController
    @EnvironmentObject private var settings: LCDPPreferences
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private var vertical: Bool { settings.edge.isSide }
    private var canAnimate: Bool {
        settings.breathing && !lowPower && !reduceMotion && !controller.isVideoActive
    }

    var body: some View {
        let dots = Array(controller.items.prefix(4))
        let leading = Array(dots.prefix(2))
        let trailing = Array(dots.dropFirst(2).prefix(2))

        ZStack {
            LCDPSurfaceBackground(appearance: settings.appearance,
                                    cornerRadius: LCDPMetrics.collapsedCornerRadius,
                                    compact: true)
            if vertical {
                VStack(spacing: 5) {
                    dotRow(trailing)
                    star
                    dotRow(leading)
                }
            } else {
                HStack(spacing: 6) {
                    dotRow(leading)
                    star
                    dotRow(trailing)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Capsule())
        .onTapGesture { controller.toggleExpanded() }
        .gesture(
            DragGesture(minimumDistance: 5)
                .onEnded { value in
                    let t = value.translation
                    let inward: CGFloat
                    switch settings.edge {
                    case .bottom: inward = -t.height
                    case .left: inward = t.width
                    case .right: inward = -t.width
                    }
                    if inward > 14 { controller.toggleExpanded() }
                }
        )
        .onAppear { startBreathing() }
        .onChange(of: canAnimate) { _ in startBreathing() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            startBreathing()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Dock")
        .accessibilityValue(controller.items.isEmpty ? "空" : "\(controller.items.count) 个应用")
        .accessibilityHint("轻点展开")
        .accessibilityAddTraits(.isButton)
    }

    private var star: some View {
        Image(systemName: "sparkle")
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(
                LinearGradient(colors: [Color.white, Color(red: 0.82, green: 0.93, blue: 1.0)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .shadow(color: Color.cyan.opacity(0.55), radius: breathing ? 5 : 1.5)
            .scaleEffect(breathing ? 1.08 : 0.94)
            .opacity(breathing ? 1.0 : 0.82)
    }

    private func dotRow(_ items: [LCDPItem]) -> some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                LCDPStatusDot(item: item, current: controller.currentUUID == item.uuid,
                                compact: true)
                    .offset(x: breathing && settings.edge == .bottom ? (items.first?.id == item.id ? 1.5 : -1.5) : 0,
                            y: breathing && vertical ? (items.first?.id == item.id ? 1.5 : -1.5) : 0)
                    .opacity(breathing ? 0.95 : 0.55)
            }
        }
    }

    private func startBreathing() {
        guard canAnimate else {
            breathing = false
            return
        }
        breathing = false
        withAnimation(.easeInOut(duration: 1.9).repeatForever(autoreverses: true)) {
            breathing = true
        }
    }
}

// MARK: - Expanded Dock

@available(iOS 16.0, *)
struct LCDPExpandedView: View {
    @EnvironmentObject private var controller: LCDPController
    @EnvironmentObject private var settings: LCDPPreferences
    @State private var dragStartFraction: Double?

    private var vertical: Bool { settings.edge.isSide }

    var body: some View {
        ZStack {
            LCDPSurfaceBackground(appearance: settings.appearance,
                                    cornerRadius: LCDPMetrics.cornerRadius)
            if controller.items.isEmpty {
                Text("暂无任务")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(8)
            } else {
            ScrollView(vertical ? Axis.Set.vertical : Axis.Set.horizontal, showsIndicators: false) {
                if vertical {
                    VStack(spacing: LCDPMetrics.iconSpacing) {
                        ForEach(controller.items) { item in
                            LCDPIconButton(item: item)
                        }
                    }
                    .padding(LCDPMetrics.contentPadding)
                } else {
                    HStack(spacing: LCDPMetrics.iconSpacing) {
                        ForEach(controller.items) { item in
                            LCDPIconButton(item: item)
                        }
                    }
                    .padding(LCDPMetrics.contentPadding)
                }
            }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: LCDPMetrics.cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: LCDPMetrics.cornerRadius, style: .continuous))
        .simultaneousGesture(relocationGesture)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dock")
    }

    /// Long-press relocation is provided by the context menu's edge actions;
    /// this drag adjusts the fine position while the Dock is already open,
    /// matching Seal's "沿边缘拖动可微调位置".
    private var relocationGesture: some Gesture {
        DragGesture(minimumDistance: 16)
            .onChanged { value in
                if dragStartFraction == nil { dragStartFraction = settings.fraction }
                guard let start = dragStartFraction else { return }
                let window = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }.first?.windows.first
                let bounds = window?.bounds ?? UIScreen.main.bounds
                let insets = window?.safeAreaInsets ?? .zero
                let frame = LCDPMetrics(bounds: bounds, safeInsets: insets, edge: settings.edge,
                                          fraction: CGFloat(start), itemCount: controller.items.count,
                                          expanded: true).frame
                if vertical {
                    let usable = max(1, bounds.height - insets.top - insets.bottom - frame.height)
                    settings.fraction = min(0.88, max(0.12, start + Double(value.translation.height / usable)))
                } else {
                    let usable = max(1, bounds.width - insets.left - insets.right - frame.width)
                    settings.fraction = min(0.88, max(0.12, start + Double(value.translation.width / usable)))
                }
            }
            .onEnded { _ in dragStartFraction = nil }
    }
}

// MARK: - Icon

@available(iOS 16.0, *)
struct LCDPIconButton: View {
    @EnvironmentObject private var controller: LCDPController
    @EnvironmentObject private var settings: LCDPPreferences
    let item: LCDPItem

    var body: some View {
        Button {
            controller.activate(item)
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    iconView
                        .frame(width: LCDPMetrics.iconSize, height: LCDPMetrics.iconSize)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(Color.white.opacity(0.25), lineWidth: 0.6)
                        )
                        .shadow(color: Color.black.opacity(0.22), radius: 4, x: 0, y: 2)
                    if item.isLaunching || item.isStopping {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.black.opacity(0.42))
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(.white)
                    }
                }
                LCDPStatusDot(item: item, current: controller.currentUUID == item.uuid,
                                compact: false)
                    .frame(height: 5)
            }
            .frame(width: LCDPMetrics.iconSize, height: LCDPMetrics.iconSize + 9)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                controller.activate(item)
            } label: {
                Label(item.isRunning ? "切换应用" : "重新启动",
                      systemImage: item.isRunning ? "arrow.up.forward.app" : "play.circle")
            }
            if item.isRunning {
                Button(role: .destructive) {
                    controller.stop(item)
                } label: {
                    Label("结束运行", systemImage: "stop.circle")
                }
            }
            Button {
                controller.hide(item)
            } label: {
                Label("从 Dock 隐藏", systemImage: "eye.slash")
            }
            Button(role: .destructive) {
                controller.remove(item)
            } label: {
                Label("从最近列表移除", systemImage: "xmark.circle")
            }
            Divider()
            Button {
                settings.edge = .left
            } label: {
                Label("Dock 停靠左侧", systemImage: "rectangle.leadinghalf.inset.filled")
            }
            Button {
                settings.edge = .bottom
            } label: {
                Label("Dock 停靠底部", systemImage: "rectangle.bottomhalf.inset.filled")
            }
            Button {
                settings.edge = .right
            } label: {
                Label("Dock 停靠右侧", systemImage: "rectangle.trailinghalf.inset.filled")
            }
        }
        .onDrag {
            NSItemProvider(object: item.id as NSString)
        }
        .onDrop(of: [UTType.text], delegate: LCDPDropDelegate(target: item, controller: controller))
        .accessibilityLabel(item.name)
        .accessibilityValue(item.isRunning ? "运行中" : "已停止")
        .accessibilityHint("轻点切换，长按显示更多操作")
    }

    @ViewBuilder
    private var iconView: some View {
        if let icon = item.icon {
            Image(uiImage: icon)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
        } else {
            ZStack {
                LinearGradient(
                    colors: [Color(red: 0.24, green: 0.55, blue: 1.0),
                             Color(red: 0.47, green: 0.35, blue: 0.92)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
                Text(String(item.name.prefix(1)))
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
            }
        }
    }
}

@available(iOS 16.0, *)
private struct LCDPDropDelegate: DropDelegate {
    let target: LCDPItem
    let controller: LCDPController

    func performDrop(info: DropInfo) -> Bool {
        guard let provider = info.itemProviders(for: [.text]).first else { return false }
        provider.loadObject(ofClass: NSString.self) { object, _ in
            guard let identifier = object as? NSString else { return }
            DispatchQueue.main.async {
                controller.move(item: identifier as String, before: target.id)
            }
        }
        return true
    }
}

// MARK: - Status indicator

@available(iOS 16.0, *)
struct LCDPStatusDot: View {
    let item: LCDPItem
    let current: Bool
    var compact: Bool = false

    var body: some View {
        Group {
            if item.isLaunching || item.isStopping {
                Circle()
                    .fill(Color.orange)
                    .frame(width: 5, height: 5)
            } else if item.isRunning {
                if current {
                    Capsule(style: .continuous)
                        .fill(Color(red: 0.22, green: 0.92, blue: 0.52))
                        .frame(width: compact ? 8 : LCDPMetrics.activeBarWidth,
                               height: compact ? 3 : LCDPMetrics.activeBarHeight)
                } else {
                    Circle()
                        .fill(Color(red: 0.25, green: 0.90, blue: 0.55))
                        .frame(width: 5, height: 5)
                }
            } else {
                Circle()
                    .strokeBorder(Color.white.opacity(0.78), lineWidth: 1.1)
                    .frame(width: 5, height: 5)
            }
        }
    }
}
