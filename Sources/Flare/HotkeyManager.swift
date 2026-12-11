import Carbon
import FlareCore
import Foundation

public struct ParsedHotkey: Equatable {
    public let keyCode: UInt32
    public let modifiers: UInt32
}

public enum HotkeyAction {
    case toggleLauncher
    case toggleApp(app: String, toggle: Bool)
}

@MainActor
public final class HotkeyManager {
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: HotkeyAction] = [:]
    private var nextID: UInt32 = 1
    private var eventHandlerRef: EventHandlerRef?
    private let signature: OSType = 0x464C5245 // 'FLRE'

    public var onAction: ((HotkeyAction) -> Void)?
    public private(set) var launcherHotkeyError: String?

    public init() {
        installHandler()
    }

    public func shutdown() {
        unregisterAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }

    public func reload(config: FlareConfig) {
        unregisterAll()
        launcherHotkeyError = nil

        if let parsed = Self.parseShortcut(config.launcherHotkey) {
            let status = register(parsed: parsed, action: .toggleLauncher)
            if status != noErr {
                launcherHotkeyError = "Could not register \(config.launcherHotkey) (OSStatus \(status)) — unbind it in System Settings → Keyboard Shortcuts → Spotlight"
            }
        } else {
            launcherHotkeyError = "Invalid launcher_hotkey: \(config.launcherHotkey)"
        }

        for binding in config.appHotkeys {
            guard let parsed = Self.parseShortcut(binding.shortcut) else { continue }
            _ = register(parsed: parsed, action: .toggleApp(app: binding.app, toggle: binding.toggle))
        }
    }

    public func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        actions.removeAll()
    }

    private func register(parsed: ParsedHotkey, action: HotkeyAction) -> OSStatus {
        let id = nextID
        nextID += 1
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: signature, id: id)
        let status = RegisterEventHotKey(
            parsed.keyCode,
            parsed.modifiers,
            hotKeyID,
            GetEventDispatcherTarget(),
            0,
            &ref
        )
        if status == noErr, let ref {
            hotKeyRefs[id] = ref
            actions[id] = action
        }
        return status
    }

    private func installHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            let err = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard err == noErr else { return err }
            let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
            let id = hotKeyID.id
            MainActor.assumeIsolated {
                manager.handleHotKey(id: id)
            }
            return noErr
        }
        InstallEventHandler(
            GetEventDispatcherTarget(),
            callback,
            1,
            &eventSpec,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func handleHotKey(id: UInt32) {
        guard let action = actions[id] else { return }
        onAction?(action)
    }

    // MARK: - Shortcut Parser

    public static func parseShortcut(_ shortcut: String) -> ParsedHotkey? {
        let parts = shortcut
            .lowercased()
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard !parts.isEmpty else { return nil }

        var modifiers: UInt32 = 0
        var keyName: String? = nil

        for part in parts {
            switch part {
            case "cmd", "command", "⌘":
                modifiers |= UInt32(cmdKey)
            case "ctrl", "control", "⌃":
                modifiers |= UInt32(controlKey)
            case "opt", "option", "alt", "⌥":
                modifiers |= UInt32(optionKey)
            case "shift", "⇧":
                modifiers |= UInt32(shiftKey)
            case "hyper":
                modifiers |= UInt32(cmdKey | controlKey | optionKey | shiftKey)
            case "meh":
                modifiers |= UInt32(controlKey | optionKey | shiftKey)
            default:
                keyName = part
            }
        }

        guard let key = keyName, let keyCode = keyCodeMap[key] else { return nil }
        return ParsedHotkey(keyCode: keyCode, modifiers: modifiers)
    }

    private static let keyCodeMap: [String: UInt32] = [
        "a": UInt32(kVK_ANSI_A), "b": UInt32(kVK_ANSI_B), "c": UInt32(kVK_ANSI_C),
        "d": UInt32(kVK_ANSI_D), "e": UInt32(kVK_ANSI_E), "f": UInt32(kVK_ANSI_F),
        "g": UInt32(kVK_ANSI_G), "h": UInt32(kVK_ANSI_H), "i": UInt32(kVK_ANSI_I),
        "j": UInt32(kVK_ANSI_J), "k": UInt32(kVK_ANSI_K), "l": UInt32(kVK_ANSI_L),
        "m": UInt32(kVK_ANSI_M), "n": UInt32(kVK_ANSI_N), "o": UInt32(kVK_ANSI_O),
        "p": UInt32(kVK_ANSI_P), "q": UInt32(kVK_ANSI_Q), "r": UInt32(kVK_ANSI_R),
        "s": UInt32(kVK_ANSI_S), "t": UInt32(kVK_ANSI_T), "u": UInt32(kVK_ANSI_U),
        "v": UInt32(kVK_ANSI_V), "w": UInt32(kVK_ANSI_W), "x": UInt32(kVK_ANSI_X),
        "y": UInt32(kVK_ANSI_Y), "z": UInt32(kVK_ANSI_Z),
        "0": UInt32(kVK_ANSI_0), "1": UInt32(kVK_ANSI_1), "2": UInt32(kVK_ANSI_2),
        "3": UInt32(kVK_ANSI_3), "4": UInt32(kVK_ANSI_4), "5": UInt32(kVK_ANSI_5),
        "6": UInt32(kVK_ANSI_6), "7": UInt32(kVK_ANSI_7), "8": UInt32(kVK_ANSI_8),
        "9": UInt32(kVK_ANSI_9),
        "space": UInt32(kVK_Space),
        "return": UInt32(kVK_Return),
        "enter": UInt32(kVK_Return),
        "tab": UInt32(kVK_Tab),
        "escape": UInt32(kVK_Escape),
        "esc": UInt32(kVK_Escape),
        "delete": UInt32(kVK_Delete),
        "backspace": UInt32(kVK_Delete),
        "minus": UInt32(kVK_ANSI_Minus), "-": UInt32(kVK_ANSI_Minus),
        "equal": UInt32(kVK_ANSI_Equal), "=": UInt32(kVK_ANSI_Equal),
        "slash": UInt32(kVK_ANSI_Slash), "/": UInt32(kVK_ANSI_Slash),
        "backslash": UInt32(kVK_ANSI_Backslash), "\\": UInt32(kVK_ANSI_Backslash),
        "semicolon": UInt32(kVK_ANSI_Semicolon), ";": UInt32(kVK_ANSI_Semicolon),
        "quote": UInt32(kVK_ANSI_Quote), "'": UInt32(kVK_ANSI_Quote),
        "comma": UInt32(kVK_ANSI_Comma), ",": UInt32(kVK_ANSI_Comma),
        "period": UInt32(kVK_ANSI_Period), ".": UInt32(kVK_ANSI_Period),
        "grave": UInt32(kVK_ANSI_Grave), "`": UInt32(kVK_ANSI_Grave),
        "leftbracket": UInt32(kVK_ANSI_LeftBracket), "[": UInt32(kVK_ANSI_LeftBracket),
        "rightbracket": UInt32(kVK_ANSI_RightBracket), "]": UInt32(kVK_ANSI_RightBracket),
    ]
}
