import Foundation
import SwiftUI

@MainActor
@Observable
final class PreferencesStore {
    private enum Key {
        static let alwaysOnTop = "grindstone.pref.alwaysOnTop"
        static let pauseColor = "grindstone.pref.pauseColor"
        static let defaultAreaColor = "grindstone.pref.defaultAreaColor"
        static let legacyDefaultActivityColor = "grindstone.pref.defaultActivityColor"
        static let legacyDefaultTaskColor = "grindstone.pref.defaultTaskColor"
        static let isTasksPaneVisible = "grindstone.pref.isTasksPaneVisible"
        static let shortcuts = "grindstone.pref.shortcuts"
    }

    private let defaults: UserDefaults

    var onAlwaysOnTopChanged: ((Bool) -> Void)?
    var onTasksPaneVisibilityChanged: ((Bool) -> Void)?
    var onShortcutsChanged: (([HotKeyAction: HotKeyShortcut]) -> Void)?

    var alwaysOnTop: Bool {
        didSet {
            defaults.set(alwaysOnTop, forKey: Key.alwaysOnTop)
            onAlwaysOnTopChanged?(alwaysOnTop)
        }
    }

    var isTasksPaneVisible: Bool {
        didSet {
            defaults.set(isTasksPaneVisible, forKey: Key.isTasksPaneVisible)
            onTasksPaneVisibilityChanged?(isTasksPaneVisible)
        }
    }

    var pauseColorRGBA: RGBAColor {
        didSet { Self.encode(pauseColorRGBA, forKey: Key.pauseColor, in: defaults) }
    }

    var defaultAreaColorRGBA: RGBAColor {
        didSet { Self.encode(defaultAreaColorRGBA, forKey: Key.defaultAreaColor, in: defaults) }
    }

    /// Maps each action to its bound shortcut (omitted key means unassigned).
    private(set) var shortcuts: [HotKeyAction: HotKeyShortcut] {
        didSet {
            Self.encode(shortcuts, forKey: Key.shortcuts, in: defaults)
            onShortcutsChanged?(shortcuts)
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.alwaysOnTop = defaults.object(forKey: Key.alwaysOnTop) as? Bool ?? true
        self.isTasksPaneVisible = defaults.object(forKey: Key.isTasksPaneVisible) as? Bool ?? true
        self.pauseColorRGBA = Self.decode(RGBAColor.self, forKey: Key.pauseColor, in: defaults) ?? .defaultPauseAmber
        self.defaultAreaColorRGBA = Self.decode(RGBAColor.self, forKey: Key.defaultAreaColor, in: defaults)
            ?? Self.decode(RGBAColor.self, forKey: Key.legacyDefaultActivityColor, in: defaults)
            ?? Self.decode(RGBAColor.self, forKey: Key.legacyDefaultTaskColor, in: defaults)
            ?? .defaultFocusBlue
        self.shortcuts = Self.decode([HotKeyAction: HotKeyShortcut].self, forKey: Key.shortcuts, in: defaults)
            ?? Self.defaultShortcuts()
    }

    var pauseColor: Color {
        get { pauseColorRGBA.color }
        set { pauseColorRGBA = RGBAColor(color: newValue) }
    }

    var defaultAreaColor: Color {
        get { defaultAreaColorRGBA.color }
        set { defaultAreaColorRGBA = RGBAColor(color: newValue) }
    }

    func shortcut(for action: HotKeyAction) -> HotKeyShortcut? {
        shortcuts[action]
    }

    func setShortcut(_ shortcut: HotKeyShortcut?, for action: HotKeyAction) {
        var updated = shortcuts
        if let shortcut {
            for (existingAction, existingShortcut) in updated where existingShortcut == shortcut && existingAction != action {
                updated.removeValue(forKey: existingAction)
            }
            updated[action] = shortcut
        } else {
            updated.removeValue(forKey: action)
        }
        shortcuts = updated
    }

    func resetColorsToDefaults() {
        pauseColorRGBA = .defaultPauseAmber
        defaultAreaColorRGBA = .defaultFocusBlue
    }

    func resetShortcutsToDefaults() {
        shortcuts = Self.defaultShortcuts()
    }

    static func defaultShortcuts() -> [HotKeyAction: HotKeyShortcut] {
        Dictionary(uniqueKeysWithValues: HotKeyAction.allCases.map { ($0, $0.defaultShortcut) })
    }

    private static func encode<T: Encodable>(_ value: T, forKey key: String, in defaults: UserDefaults) {
        if let data = JSONCodec.encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, forKey key: String, in defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return JSONCodec.decode(type, from: data)
    }
}
