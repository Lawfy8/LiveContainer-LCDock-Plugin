import Foundation
import UIKit
import SwiftUI
import Combine

@available(iOS 16.0, *)
final class LCDPController: NSObject, ObservableObject {
    static let shared = LCDPController()

    @Published private(set) var items: [LCDPItem] = []
    @Published var expanded: Bool = false {
        didSet {
            guard oldValue != expanded else { return }
            updateHostFrame(animated: true)
            updateDismissWindow()
        }
    }
    @Published var currentUUID: String?
    @Published var launchingUUID: String?
    @Published var stoppingUUID: String?
    @Published var isVideoActive: Bool = false { didSet { updateVisibility() } }
    @Published var isDockHidden: Bool = false

    private let settings = LCDPPreferences.shared
    private let store = LCDPStore.shared
    private var cancellables = Set<AnyCancellable>()
    private var dockWindow: UIWindow?
    private var dismissWindow: UIWindow?
    private var entryWindow: UIWindow?
    private var host: UIHostingController<AnyView>?
    private var entryHost: UIHostingController<AnyView>?
    private var settingsHost: UIHostingController<AnyView>?
    private var lastEntryFrame: CGRect = .zero
    private var lastEntryVisible: Bool?
    private var timer: Timer?
    private var started = false
    private var settingsPresented = false
    private var lastRunningUUIDs: Set<String> = []
    private var launchStartedAt: Date?
    private var revealedWhileHidden = false
    private var edgeRecognizers: [UIScreenEdgePanGestureRecognizer] = []
    private weak var gestureWindow: UIWindow?

    private struct RunningSnapshot {
        let uuid: String
        let name: String
        let info: NSObject?
        let view: UIView?
    }
    private var snapshots: [String: RunningSnapshot] = [:]

    private override init() { super.init() }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true
        LCDockNSLog("[LCDock] plugin started in host")
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.syncFromRuntime()
                self?.updateHostFrame(animated: true)
                self?.updateVisibility()
            }
            .store(in: &cancellables)
        syncFromRuntime()
    }

    func stop() {
        started = false
        timer?.invalidate()
        timer = nil
        cancellables.removeAll()
        if let window = gestureWindow { edgeRecognizers.forEach { window.removeGestureRecognizer($0) } }
        edgeRecognizers.removeAll()
        gestureWindow = nil
        dockWindow?.isHidden = true
        dismissWindow?.isHidden = true
        entryWindow?.isHidden = true
        dockWindow = nil; dismissWindow = nil; entryWindow = nil
        host = nil; entryHost = nil
    }

    private func tick() {
        syncFromRuntime()
        pollGuestMedia()
        refreshSettingsEntry()
    }

    // MARK: - Runtime reflection

    private func managerClass() -> AnyClass? {
        if let cls = LCDockFindClassContaining("MultitaskDockManager") { return cls }
        for name in ["LiveContainerSwiftUI.MultitaskDockManager",
                     "_TtC20LiveContainerSwiftUI20MultitaskDockManager"] {
            if let cls = NSClassFromString(name) { return cls }
        }
        return nil
    }

    private func managerObject() -> AnyObject? {
        if let shared = LCDockDockManagerShared() { return shared as AnyObject }
        guard let cls = managerClass() else { return nil }
        let sel = Selector(("shared"))
        guard (cls as AnyObject).responds(to: sel) else { return nil }
        return (cls as AnyObject).perform(sel)?.takeUnretainedValue() as AnyObject?
    }

    private func extractArray(_ value: Any, depth: Int = 0) -> [AnyObject]? {
        if let array = value as? [AnyObject] { return array }
        if let array = value as? NSArray { return array.map { $0 as AnyObject } }
        guard depth < 4 else { return nil }
        let mirror = Mirror(reflecting: value)
        for child in mirror.children {
            if let found = extractArray(child.value, depth: depth + 1) { return found }
        }
        return nil
    }

    private func child(_ object: Any, label: String) -> Any? {
        let mirror = Mirror(reflecting: object)
        if let direct = mirror.children.first(where: { $0.label == label }) { return direct.value }
        return mirror.children.first(where: { ($0.label ?? "").hasSuffix(label) })?.value
    }

    private func unwrap(_ value: Any?) -> Any? {
        guard let value else { return nil }
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional { return mirror.children.first?.value }
        return value
    }

    private func readSnapshots() -> [String: RunningSnapshot] {
        guard let manager = managerObject() else { return [:] }
        var apps: [AnyObject] = []
        // Do NOT call KVC valueForKey:@"apps" here: Swift @Published is a
        // non-Objective-C struct and can crash KVC. Mirror is read-only and
        // safe for this property wrapper.
        let mirror = Mirror(reflecting: manager)
        if let appsChild = mirror.children.first(where: { ($0.label ?? "").contains("apps") }),
           let found = extractArray(appsChild.value) {
            apps = found
        } else {
            for child in mirror.children {
                if let found = extractArray(child.value) { apps = found; break }
            }
        }
        var result: [String: RunningSnapshot] = [:]
        for app in apps {
            guard let object = app as? NSObject else { continue }
            var uuid = ""
            var name = ""
            if let value = child(object, label: "appUUID") as? String { uuid = value }
            if let value = child(object, label: "appName") as? String { name = value }
            guard !uuid.isEmpty else { continue }
            let info = unwrap(child(object, label: "appInfo")) as? NSObject
            let view = unwrap(child(object, label: "view")) as? UIView
            result[uuid] = RunningSnapshot(uuid: uuid, name: name, info: info, view: view)
        }
        return result
    }

    private func iconCacheURL(_ uuid: String) -> URL? {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("LCDockIcons", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("\(uuid).png")
    }

    private func saveIcon(_ image: UIImage?, uuid: String) {
        guard let image, let url = iconCacheURL(uuid), let data = image.pngData() else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func loadIcon(uuid: String) -> UIImage? {
        guard let url = iconCacheURL(uuid), let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    func syncFromRuntime() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.syncFromRuntime() }
            return
        }
        let running = readSnapshots()
        let runningUUIDs = Set(running.keys)
        let dark = UserDefaults.standard.bool(forKey: "darkModeIcon")

        for (uuid, snap) in running where !lastRunningUUIDs.contains(uuid) {
            let summary = LCDockAppInfoSummary(snap.info)
            let name = !snap.name.isEmpty ? snap.name : (summary["name"] ?? "App")
            saveIcon(LCDockIconForAppInfo(snap.info, dark), uuid: uuid)
            store.record(uuid: uuid, bundleId: summary["bundleId"] ?? "", name: name,
                         relativePath: summary["relativePath"])
        }
        lastRunningUUIDs = runningUUIDs
        snapshots = running

        if let launching = launchingUUID {
            if running[launching] != nil || Date().timeIntervalSince(launchStartedAt ?? Date()) > 8 {
                launchingUUID = nil
                launchStartedAt = nil
            }
        }

        let hidden = store.hiddenUUIDs()
        let records = store.loadRecent().filter { !hidden.contains($0.uuid) }
        var built: [LCDPItem] = []
        for record in records {
            let snap = running[record.uuid]
            let summary = snap.map { LCDockAppInfoSummary($0.info) } ?? [:]
            let name = snap?.name.isEmpty == false ? snap!.name : (summary["name"] ?? record.name)
            let image: UIImage?
            if let snap, let live = LCDockIconForAppInfo(snap.info, dark) {
                image = live
            } else {
                image = loadIcon(uuid: record.uuid)
            }
            built.append(LCDPItem(
                id: record.uuid, uuid: record.uuid,
                bundleId: summary["bundleId"] ?? record.bundleId,
                name: name, icon: image,
                isRunning: runningUUIDs.contains(record.uuid),
                isLaunching: launchingUUID == record.uuid,
                isStopping: stoppingUUID == record.uuid,
                isHome: false))
        }
        if let current = currentUUID, !built.contains(where: { $0.uuid == current }) { currentUUID = nil }
        items = built
        if items.isEmpty { expanded = false }
        updateVisibility()
        updateHostFrame(animated: true)
        updateDismissWindow()
    }

    // MARK: - Actions

    func toggleExpanded() {
        if !expanded && isSuppressedByPolicy { revealedWhileHidden = true }
        expanded.toggle()
    }

    func collapse() {
        if expanded { expanded = false }
        if revealedWhileHidden {
            revealedWhileHidden = false
            updateVisibility()
        }
    }

    func activate(_ item: LCDPItem) {
        guard !item.isStopping else { return }
        if item.isRunning {
            if let view = snapshots[item.uuid]?.view {
                LCDockActivateGuestView(view)
                currentUUID = item.uuid
            }
            collapse()
            return
        }
        relaunch(item)
        collapse()
    }

    func relaunch(_ item: LCDPItem) {
        guard launchingUUID == nil else { return }
        guard let record = store.loadRecent().first(where: { $0.uuid == item.uuid }) else { return }
        launchingUUID = item.uuid
        launchStartedAt = Date()
        let defaults = UserDefaults.standard
        defaults.set(record.relativePath ?? record.bundleId, forKey: "selected")
        defaults.set(record.uuid, forKey: "selectedContainer")
        LCDockLaunchMultitaskGuest(record.name)
        syncFromRuntime()
    }

    func stop(_ item: LCDPItem) {
        guard item.isRunning, stoppingUUID == nil, let view = snapshots[item.uuid]?.view else { return }
        stoppingUUID = item.uuid
        syncFromRuntime()
        LCDockTerminateGuestView(view)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.stoppingUUID = nil
            self?.syncFromRuntime()
        }
    }

    func hide(_ item: LCDPItem) {
        store.setHidden(true, uuid: item.uuid)
        syncFromRuntime()
    }

    func restoreHidden(_ item: LCDPItem) {
        store.setHidden(false, uuid: item.uuid)
        syncFromRuntime()
    }

    func restoreAllHidden() {
        store.clearHidden()
        syncFromRuntime()
    }

    func remove(_ item: LCDPItem) {
        store.remove(uuid: item.uuid)
        syncFromRuntime()
    }

    func move(item source: String, before destination: String) {
        store.move(from: source, before: destination)
        syncFromRuntime()
    }

    // MARK: - Settings entry inside LiveContainer Settings

    private var activeScene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }

    private var hostWindow: UIWindow? {
        guard let scene = activeScene else { return nil }
        return scene.windows.first(where: { $0.isKeyWindow && $0.windowLevel == .normal })
            ?? scene.windows.first(where: { $0.windowLevel == .normal })
            ?? scene.windows.first
    }

    private func topViewController() -> UIViewController? {
        func top(_ root: UIViewController?) -> UIViewController? {
            guard let root else { return nil }
            if let presented = root.presentedViewController, !presented.isBeingDismissed { return top(presented) }
            if let nav = root as? UINavigationController { return top(nav.topViewController ?? nav) }
            if let tab = root as? UITabBarController { return top(tab.selectedViewController ?? tab) }
            return root
        }
        return top(hostWindow?.rootViewController)
    }

    private func collectTexts(_ view: UIView, into texts: inout [String], depth: Int = 0) {
        guard depth < 18 else { return }
        if let label = view.accessibilityLabel, !label.isEmpty { texts.append(label) }
        if let label = view.accessibilityIdentifier, !label.isEmpty { texts.append(label) }
        if let label = (view as? UILabel)?.text { texts.append(label) }
        if let label = (view as? UIButton)?.currentTitle { texts.append(label) }
        if let label = (view as? UITextField)?.text { texts.append(label) }
        if let elements = view.accessibilityElements as? [AnyObject] {
            for element in elements {
                if let object = element as? NSObject {
                    let sel = Selector(("accessibilityLabel"))
                    if object.responds(to: sel),
                       let raw = object.perform(sel)?.takeUnretainedValue() as? String,
                       !raw.isEmpty {
                        texts.append(raw)
                    }
                }
            }
        }
        for sub in view.subviews { collectTexts(sub, into: &texts, depth: depth + 1) }
    }

    private func isLCSettingsVisible() -> Bool {
        guard !settingsPresented, let top = topViewController() else { return false }
        let typeName = String(reflecting: type(of: top)) + " " + NSStringFromClass(type(of: top))
        if typeName.contains("LCSettingsView") { return true }
        var texts: [String] = []
        collectTexts(top.view, into: &texts)
        let joined = texts.joined(separator: "\n")
        let primary = ["外观", "Appearance", "外觀"]
        let secondary = ["数据管理", "导入证书", "向LiveContainer加载模块", "JIT启用工具",
                         "免JIT模式", "多LiveContainer", "清理缓存", "Data Management",
                         "Import Certificate", "JIT Enabler", "Clean Caches"]
        let hasPrimary = primary.contains { joined.contains($0) }
        let secondaryCount = secondary.filter { joined.contains($0) }.count
        return hasPrimary && secondaryCount >= 1
    }

    private func descendants(of controller: UIViewController) -> [UIViewController] {
        var result: [UIViewController] = [controller]
        for child in controller.children { result.append(contentsOf: descendants(of: child)) }
        return result
    }

    private func isSettingsTabSelected() -> Bool {
        guard !settingsPresented, let window = hostWindow, let root = window.rootViewController else { return false }
        let settingsTitles: Set<String> = ["设置", "設定", "Settings"]
        // SwiftUI TabView is backed by UITabBarController on iOS 16-18 and
        // still exposes the selected tab item on newer liquid-glass tab bars.
        for controller in descendants(of: root) {
            if let tab = controller as? UITabBarController {
                let title = tab.selectedViewController?.tabBarItem.title
                    ?? tab.tabBar.selectedItem?.title ?? ""
                if settingsTitles.contains(title) { return true }
            }
        }
        var bars: [UITabBar] = []
        func findBars(_ view: UIView) {
            if let bar = view as? UITabBar { bars.append(bar) }
            for sub in view.subviews { findBars(sub) }
        }
        findBars(root.view)
        for bar in bars {
            if let title = bar.selectedItem?.title, settingsTitles.contains(title) { return true }
        }
        // Fallback for custom tab bars (e.g. 3.8.18 add-on tabs) that draw
        // SwiftUI buttons instead of a UITabBar: inspect selected accessibility
        // traits and visible settings labels.
        var selectedTitles: [String] = []
        func findSelected(_ view: UIView, depth: Int = 0) {
            guard depth < 20 else { return }
            if view.isAccessibilityElement, view.accessibilityTraits.contains(.selected),
               let label = view.accessibilityLabel, !label.isEmpty {
                selectedTitles.append(label)
            }
            for sub in view.subviews { findSelected(sub, depth: depth + 1) }
        }
        findSelected(root.view)
        if selectedTitles.contains(where: { settingsTitles.contains($0) }) { return true }
        return isLCSettingsVisible()
    }

    private func ensureEntryWindow() {
        guard entryWindow == nil, let scene = activeScene else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 2
        window.backgroundColor = .clear
        let controller = UIHostingController(rootView: AnyView(LCDPEntryButton(controller: self)))
        controller.view.backgroundColor = .clear
        window.rootViewController = controller
        entryHost = controller
        entryWindow = window
    }

    private func refreshSettingsEntry() {
        guard started, let scene = activeScene else { return }
        ensureEntryWindow()
        // The entry belongs to LiveContainer's own Settings tab only.
        let visible = isSettingsTabSelected()
        guard let entryWindow, let entryHost else { return }
        if lastEntryVisible != visible {
            lastEntryVisible = visible
            entryWindow.isHidden = !visible
        }
        guard visible, let window = hostWindow else { return }
        let bounds = window.bounds
        let width = max(200, bounds.width - 32)
        let size = CGSize(width: width, height: 52)
        var y: CGFloat
        if let row = findSettingsRow(containing: ["多任务", "Multitasking", "多工"]) {
            // Sit directly under the Multitasking row (covering its footer),
            // matching the native inset-grouped settings card geometry.
            y = row.maxY + 10
        } else {
            let safeBottom = window.safeAreaInsets.bottom
            y = bounds.height - safeBottom - size.height - 92
        }
        let frame = CGRect(x: 16, y: y, width: width, height: size.height)
        if abs(frame.minY - lastEntryFrame.minY) > 0.5 ||
            abs(frame.width - lastEntryFrame.width) > 0.5 ||
            abs(frame.height - lastEntryFrame.height) > 0.5 {
            lastEntryFrame = frame
            entryWindow.frame = frame
            entryHost.view.frame = CGRect(origin: .zero, size: frame.size)
        }
    }

    private func matchingText(_ view: UIView) -> String? {
        if let text = (view as? UILabel)?.text, !text.isEmpty { return text }
        if let text = (view as? UIButton)?.currentTitle, !text.isEmpty { return text }
        if let text = view.accessibilityLabel, !text.isEmpty { return text }
        return nil
    }

    private func findSettingsRow(in view: UIView, containing titles: [String], depth: Int = 0) -> CGRect? {
        guard depth < 24 else { return nil }
        if let text = matchingText(view),
           titles.contains(where: { text == $0 || text.hasPrefix($0 + " ") }) {
            let frame = view.convert(view.bounds, to: nil)
            if frame.width > 0 && frame.height > 0 && frame.minY > 0 && frame.minY < UIScreen.main.bounds.height {
                return frame
            }
        }
        if let elements = view.accessibilityElements as? [AnyObject] {
            for case let element as UIAccessibilityElement in elements {
                guard let label = element.accessibilityLabel else { continue }
                if titles.contains(where: { label == $0 || label.hasPrefix($0 + " ") }) {
                    let frame = element.accessibilityFrame
                    if frame.width > 0 && frame.height > 0 { return frame }
                }
            }
        }
        for sub in view.subviews {
            if let frame = findSettingsRow(in: sub, containing: titles, depth: depth + 1) { return frame }
        }
        return nil
    }

    private func findSettingsRow(containing titles: [String]) -> CGRect? {
        guard let root = hostWindow?.rootViewController?.view else { return nil }
        return findSettingsRow(in: root, containing: titles)
    }

    func openSettings() {
        guard !settingsPresented else { return }
        settingsPresented = true
        entryWindow?.isHidden = true
        let root = AnyView(NavigationStack { LCDPSettingsView(onClose: { [weak self] in self?.closeSettings() }) })
        let host = UIHostingController(rootView: root)
        settingsHost = host
        host.modalPresentationStyle = .pageSheet
        if let presentation = host.sheetPresentationController {
            presentation.detents = [.large()]
            presentation.prefersGrabberVisible = true
        }
        DispatchQueue.main.async { [weak self, weak host] in
            guard let self, let host else { return }
            var presenter = self.hostWindow?.rootViewController
            while let next = presenter?.presentedViewController, !next.isBeingDismissed {
                presenter = next
            }
            guard let presenter else {
                self.settingsPresented = false
                self.settingsHost = nil
                return
            }
            presenter.present(host, animated: true) { [weak self] in
                if host.presentingViewController == nil {
                    self?.settingsPresented = false
                    self?.settingsHost = nil
                }
            }
        }
    }

    func closeSettings() {
        settingsHost?.dismiss(animated: true)
        settingsHost = nil
        settingsPresented = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.refreshSettingsEntry() }
    }

    // MARK: - Dock windows

    private var isLandscape: Bool { activeScene?.interfaceOrientation.isLandscape ?? false }

    private var isSuppressedByPolicy: Bool {
        if !settings.enabled { return false }
        if settings.hideInLandscape && isLandscape { return true }
        if settings.starVisibility == .smart && isVideoActive { return true }
        return false
    }

    private var isSuppressed: Bool {
        if !settings.enabled { return true }
        if revealedWhileHidden { return false }
        if LCDockSharedDefaults()?.integer(forKey: "LCMultitaskMode") == 1 { return true }
        return isSuppressedByPolicy
    }

    private func ensureWindows() {
        guard started else { return }
        if dockWindow == nil, let scene = activeScene {
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.backgroundColor = .clear
            window.isHidden = false
            let controller = UIHostingController(rootView: AnyView(
                LCDPRootView().environmentObject(self).environmentObject(settings)))
            controller.view.backgroundColor = .clear
            controller.view.isOpaque = false
            window.rootViewController = controller
            dockWindow = window
            host = controller
        }
        if dismissWindow == nil, let scene = activeScene {
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert
            window.backgroundColor = .clear
            let vc = UIViewController()
            vc.view.backgroundColor = .clear
            vc.view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(outsideTapped)))
            window.rootViewController = vc
            dismissWindow = window
        }
    }

    @objc private func outsideTapped() { collapse() }

    private func metrics() -> LCDPMetrics {
        let window = hostWindow
        return LCDPMetrics(bounds: window?.bounds ?? UIScreen.main.bounds,
                           safeInsets: window?.safeAreaInsets ?? .zero,
                           edge: settings.edge, fraction: CGFloat(settings.fraction),
                           itemCount: items.count, expanded: expanded)
    }

    func updateHostFrame(animated: Bool) {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.updateHostFrame(animated: animated) }
            return
        }
        ensureWindows()
        guard let dockWindow, let host else { return }
        let frame = metrics().frame
        let apply = {
            dockWindow.frame = frame
            host.view.frame = CGRect(origin: .zero, size: frame.size)
            self.dismissWindow?.frame = self.hostWindow?.bounds ?? UIScreen.main.bounds
        }
        if animated {
            UIView.animate(withDuration: 0.28, delay: 0, usingSpringWithDamping: 0.82,
                           initialSpringVelocity: 0.25, options: [.allowUserInteraction, .beginFromCurrentState],
                           animations: apply)
        } else { apply() }
        dockWindow.isHidden = isSuppressed
    }

    private func updateDismissWindow() {
        guard let dismissWindow else { return }
        let show = expanded && !isSuppressed
        dismissWindow.isHidden = !show
        if show { dismissWindow.windowLevel = .alert }
    }

    private func updateVisibility() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.updateVisibility() }
            return
        }
        let suppressed = isSuppressed
        isDockHidden = suppressed
        dockWindow?.isHidden = suppressed
        if suppressed && expanded { expanded = false }
        updateDismissWindow()
        updateEdgeGestures()
    }

    private func updateEdgeGestures() {
        let shouldInstall = started && isSuppressedByPolicy && !revealedWhileHidden && !items.isEmpty
        if !shouldInstall {
            if let window = gestureWindow { edgeRecognizers.forEach { window.removeGestureRecognizer($0) } }
            edgeRecognizers.removeAll(); gestureWindow = nil
            return
        }
        guard let window = hostWindow else { return }
        if gestureWindow === window && !edgeRecognizers.isEmpty { return }
        if let old = gestureWindow { edgeRecognizers.forEach { old.removeGestureRecognizer($0) } }
        edgeRecognizers.removeAll(); gestureWindow = window
        let edge: UIRectEdge = settings.edge == .bottom ? .bottom : (settings.edge == .left ? .left : .right)
        let recognizer = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(edgePan(_:)))
        recognizer.edges = edge
        window.addGestureRecognizer(recognizer)
        edgeRecognizers.append(recognizer)
    }

    @objc private func edgePan(_ gesture: UIScreenEdgePanGestureRecognizer) {
        guard gesture.state == .changed || gesture.state == .ended else { return }
        let t = gesture.translation(in: gesture.view)
        let inward: CGFloat
        switch settings.edge {
        case .bottom: inward = -t.y
        case .left: inward = t.x
        case .right: inward = -t.x
        }
        guard inward > 24 else { return }
        revealedWhileHidden = true
        expanded = true
        updateVisibility()
    }

    private func pollGuestMedia() {
        let defaults = LCDockSharedDefaults()
        let playing = defaults?.bool(forKey: "box.dock.video.active") ?? false
        let wide = defaults?.bool(forKey: "box.dock.video.wide") ?? false
        let timestamp = defaults?.double(forKey: "box.dock.video.timestamp") ?? 0
        let fresh = Date().timeIntervalSince1970 - timestamp < 2.0
        let active = playing && wide && fresh
        if active != isVideoActive { isVideoActive = active }
    }
}
