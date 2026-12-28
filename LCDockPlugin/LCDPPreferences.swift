//
//  LCDPPreferences.swift
//  LiveContainerSwiftUI
//
//  Preferences for the Seal-style Dock ("Dock 与星点").
//  The key names mirror the ones recovered from Seal 1.2.0 so that a
//  future migration can import them without a translation table.
//

import Foundation
import SwiftUI
import Combine

enum LCDPLiquidGlass {
    static var available: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }
}

enum LCDPAppearance: String, CaseIterable, Identifiable {
    case liquidGlass
    case frosted

    var id: String { rawValue }
    var title: String {
        switch self {
        case .liquidGlass: return "液态玻璃"
        case .frosted: return "经典磨砂"
        }
    }
}

enum LCDPEdge: String, CaseIterable, Identifiable {
    case left
    case bottom
    case right

    var id: String { rawValue }
    var title: String {
        switch self {
        case .left: return "左侧"
        case .bottom: return "底部"
        case .right: return "右侧"
        }
    }

    var isSide: Bool { self != .bottom }
}

enum LCDPStarVisibility: String, CaseIterable, Identifiable {
    case always
    case smart

    var id: String { rawValue }
    var title: String {
        switch self {
        case .always: return "始终显示"
        case .smart: return "智能隐藏"
        }
    }
}

/// Observable preference store. All keys live in the shared LiveContainer
/// defaults because the Dock is drawn by the host and settings are edited in
/// the host's Settings tab.
final class LCDPPreferences: ObservableObject {
    static let shared = LCDPPreferences()

    enum Keys {
        static let enabled = "box.dock.enabled"
        static let appearance = "box.dock.liquidGlass"
        static let edge = "box.dock.edge"
        static let fraction = "box.dock.bottomX"
        static let visibility = "box.dock.visibility"
        static let hideLandscape = "box.dock.hideLandscape"
        static let videoRotate = "box.dock.videoRotate"
        static let breathing = "box.dock.breathing"
        static let recent = "box.dock.recent.v1"
        static let hidden = "box.dock.hidden.v1"
        static let homeIcon = "box.dock.home.icon"
        static let homePhoto = "box.dock.home.photo"
        static let pageSize = "box.dock.pageSize"
        static let iconTransition = "box.dock.iconTransition"
        static let returnCorners = "box.dock.returnCorners"
        static let stopFade = "box.dock.stopFade"
        static let stopReveal = "box.dock.stopReveal"
        static let stopLanding = "box.dock.stopLanding"
    }

    private let defaults: UserDefaults

    @Published var appearance: LCDPAppearance {
        didSet { defaults.set(appearance == .liquidGlass, forKey: Keys.appearance) }
    }

    @Published var edge: LCDPEdge {
        didSet { defaults.set(edge.rawValue, forKey: Keys.edge) }
    }

    /// Normalised position along the current edge (0...1). On the bottom edge
    /// it is the horizontal centre; on a side edge it is the vertical centre.
    @Published var fraction: Double {
        didSet {
            let clamped = min(0.88, max(0.12, fraction))
            if abs(clamped - fraction) > 0.0001 {
                fraction = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.fraction)
        }
    }

    @Published var starVisibility: LCDPStarVisibility {
        didSet { defaults.set(starVisibility.rawValue, forKey: Keys.visibility) }
    }

    @Published var hideInLandscape: Bool {
        didSet { defaults.set(hideInLandscape, forKey: Keys.hideLandscape) }
    }

    @Published var rotateWideVideo: Bool {
        didSet { defaults.set(rotateWideVideo, forKey: Keys.videoRotate) }
    }

    @Published var breathing: Bool {
        didSet { defaults.set(breathing, forKey: Keys.breathing) }
    }

    @Published var homeIcon: String? {
        didSet { defaults.set(homeIcon, forKey: Keys.homeIcon) }
    }

    @Published var homePhotoData: Data? {
        didSet { defaults.set(homePhotoData, forKey: Keys.homePhoto) }
    }

    var enabled: Bool {
        get {
            if defaults.object(forKey: Keys.enabled) == nil { return true }
            return defaults.bool(forKey: Keys.enabled)
        }
        set {
            objectWillChange.send()
            defaults.set(newValue, forKey: Keys.enabled)
        }
    }

    /// A4 page-like grouping used by the Dock's horizontal pager. Seal stores
    /// its own pager state in the view; keeping this as a constant avoids an
    /// accidental layout change when the preference file is edited by hand.
    let pageSize = 5

    private init() {
        let store = UserDefaults.standard
        self.defaults = store

        if let stored = store.object(forKey: Keys.appearance) as? Bool {
            self.appearance = stored ? .liquidGlass : .frosted
        } else {
            self.appearance = .liquidGlass
        }

        if let raw = store.string(forKey: Keys.edge),
           let stored = LCDPEdge(rawValue: raw) {
            self.edge = stored
        } else {
            self.edge = .bottom
        }

        if store.object(forKey: Keys.fraction) != nil {
            self.fraction = min(0.88, max(0.12, store.double(forKey: Keys.fraction)))
        } else {
            self.fraction = 0.5
        }

        if let raw = store.string(forKey: Keys.visibility),
           let stored = LCDPStarVisibility(rawValue: raw) {
            self.starVisibility = stored
        } else {
            self.starVisibility = .smart
        }

        self.hideInLandscape = store.bool(forKey: Keys.hideLandscape)
        self.rotateWideVideo = store.object(forKey: Keys.videoRotate) == nil
            ? true : store.bool(forKey: Keys.videoRotate)
        self.breathing = store.object(forKey: Keys.breathing) == nil
            ? true : store.bool(forKey: Keys.breathing)
        self.homeIcon = store.string(forKey: Keys.homeIcon)
        self.homePhotoData = store.data(forKey: Keys.homePhoto)
    }

    func reset() {
        appearance = .liquidGlass
        edge = .bottom
        fraction = 0.5
        starVisibility = .smart
        hideInLandscape = false
        rotateWideVideo = true
        breathing = true
        homeIcon = nil
        homePhotoData = nil
    }

    /// "居中" when close to the middle, otherwise a percentage in the same
    /// style as the system sliders.
    var fractionLabel: String {
        if abs(fraction - 0.5) < 0.035 { return "居中" }
        return "\(Int((fraction * 100).rounded()))%"
    }
}
