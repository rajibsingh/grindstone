import Carbon.HIToolbox
import Foundation

/// App Sandbox–compatible global keyboard shortcut manager using Carbon's RegisterEventHotKey.
@MainActor
final class GlobalHotKeyService {
    private static let signature: OSType = 0x47525354 // 'GRST'

    nonisolated(unsafe) private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [HotKeyAction: EventHotKeyRef] = [:]
    private var actionHandler: ((HotKeyAction) -> Void)?

    init() {
        installHandler()
    }

    deinit {
        if let handlerRef = eventHandlerRef {
            RemoveEventHandler(handlerRef)
        }
    }

    func register(
        shortcuts: [HotKeyAction: HotKeyShortcut],
        onTrigger: @escaping (HotKeyAction) -> Void
    ) {
        self.actionHandler = onTrigger
        unregisterAll()

        for (action, shortcut) in shortcuts {
            let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.carbonID)
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(
                shortcut.keyCode,
                shortcut.carbonModifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &ref
            )
            if status == noErr, let ref {
                hotKeyRefs[action] = ref
            }
        }
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, eventRef, userData in
            guard let eventRef, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                eventRef,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == GlobalHotKeyService.signature else {
                return OSStatus(eventNotHandledErr)
            }

            let idValue = hotKeyID.id
            let service = Unmanaged<GlobalHotKeyService>.fromOpaque(userData).takeUnretainedValue()
            Task { @MainActor in
                service.handleHotKey(carbonID: idValue)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }

    private func handleHotKey(carbonID: UInt32) {
        guard let action = HotKeyAction.allCases.first(where: { $0.carbonID == carbonID }) else {
            return
        }
        actionHandler?(action)
    }
}
