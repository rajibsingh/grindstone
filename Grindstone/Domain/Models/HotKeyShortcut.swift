import AppKit
import Carbon.HIToolbox
import Foundation

enum HotKeyAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case playPause
    case restart
    case fastForward
    case toggleWindow
    case togglePin

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .playPause:
            return "Start / Pause Timer"
        case .restart:
            return "Discard Current Session"
        case .fastForward:
            return "Stop & Log Session"
        case .toggleWindow:
            return "Show / Hide Grindstone"
        case .togglePin:
            return "Toggle Always on Top"
        }
    }

    /// Unique Carbon HotKey ID per action.
    var carbonID: UInt32 {
        switch self {
        case .playPause: return 1
        case .restart: return 2
        case .fastForward: return 3
        case .toggleWindow: return 4
        case .togglePin: return 5
        }
    }

    var defaultShortcut: HotKeyShortcut {
        let ctrlOpt = UInt32(controlKey | optionKey)
        switch self {
        case .playPause:
            return HotKeyShortcut(keyCode: UInt32(kVK_ANSI_P), carbonModifiers: ctrlOpt)
        case .restart:
            return HotKeyShortcut(keyCode: UInt32(kVK_ANSI_R), carbonModifiers: ctrlOpt)
        case .fastForward:
            return HotKeyShortcut(keyCode: UInt32(kVK_ANSI_F), carbonModifiers: ctrlOpt)
        case .toggleWindow:
            return HotKeyShortcut(keyCode: UInt32(kVK_ANSI_G), carbonModifiers: ctrlOpt)
        case .togglePin:
            return HotKeyShortcut(keyCode: UInt32(kVK_ANSI_T), carbonModifiers: ctrlOpt)
        }
    }
}

struct HotKeyShortcut: Codable, Equatable, Hashable, Sendable {
    let keyCode: UInt32
    let carbonModifiers: UInt32

    var displayString: String {
        var result = ""
        if carbonModifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        result += KeyCodeLabels.label(for: keyCode)
        return result
    }

    static func from(modifierFlags: NSEvent.ModifierFlags, keyCode: UInt16) -> HotKeyShortcut? {
        let relevant = modifierFlags.intersection([.control, .option, .shift, .command])
        guard !relevant.isEmpty else { return nil }
        guard !KeyCodeLabels.modifierOnlyKeyCodes.contains(UInt32(keyCode)) else { return nil }

        var carbon: UInt32 = 0
        if relevant.contains(.control) { carbon |= UInt32(controlKey) }
        if relevant.contains(.option) { carbon |= UInt32(optionKey) }
        if relevant.contains(.shift) { carbon |= UInt32(shiftKey) }
        if relevant.contains(.command) { carbon |= UInt32(cmdKey) }
        return HotKeyShortcut(keyCode: UInt32(keyCode), carbonModifiers: carbon)
    }
}

private enum KeyCodeLabels {
    static let modifierOnlyKeyCodes: Set<UInt32> = [
        UInt32(kVK_Command), UInt32(kVK_RightCommand),
        UInt32(kVK_Shift), UInt32(kVK_RightShift),
        UInt32(kVK_Option), UInt32(kVK_RightOption),
        UInt32(kVK_Control), UInt32(kVK_RightControl),
        UInt32(kVK_CapsLock), UInt32(kVK_Function)
    ]

    static let map: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
        UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
        UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
        UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
        UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
        UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
        UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
        UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
        UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
        UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Escape): "⎋", UInt32(kVK_Delete): "⌫",
        UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
        UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
        UInt32(kVK_ANSI_Semicolon): ";", UInt32(kVK_ANSI_Quote): "'",
        UInt32(kVK_ANSI_Comma): ",", UInt32(kVK_ANSI_Period): ".",
        UInt32(kVK_ANSI_Slash): "/", UInt32(kVK_ANSI_Backslash): "\\"
    ]

    static func label(for keyCode: UInt32) -> String {
        map[keyCode] ?? "Key \(keyCode)"
    }
}
