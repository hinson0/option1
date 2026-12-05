import Carbon.HIToolbox
import Foundation
import Option1Core

enum HotkeySlot: UInt32, CaseIterable, Sendable {
    case colloquial = 1
    case persona = 2
    case popup = 3

    var bindingKeyPath: WritableKeyPath<HotkeyConfig, HotkeyBinding> {
        switch self {
        case .colloquial: \.colloquial
        case .persona: \.persona
        case .popup: \.popup
        }
    }
}

@MainActor
final class HotkeyManager {
    private static let signature: OSType = 0x4F505431 // "OPT1"

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [HotkeySlot: EventHotKeyRef] = [:]
    private var activeConfig: HotkeyConfig = .default
    private var isSuspended = false

    var onTrigger: (@MainActor (HotkeySlot) -> Void)?

    init() {
        installHandler()
    }

    deinit {
        // Explicit cleanup should happen via unregisterAll() before release on MainActor.
    }

    func apply(_ newConfig: HotkeyConfig) throws {
        let previousConfig = activeConfig
        unregisterAll()

        if isSuspended {
            activeConfig = newConfig
            return
        }

        do {
            for slot in HotkeySlot.allCases {
                try registerSlot(slot, binding: newConfig[keyPath: slot.bindingKeyPath])
            }
            activeConfig = newConfig
        } catch {
            unregisterAll()
            // Attempt to restore every slot even if one previous binding is unavailable.
            for slot in HotkeySlot.allCases {
                try? registerSlot(slot, binding: previousConfig[keyPath: slot.bindingKeyPath])
            }
            throw error
        }
    }

    func suspend() {
        guard !isSuspended else { return }
        isSuspended = true
        unregisterAll()
    }

    func resume() {
        guard isSuspended else { return }
        isSuspended = false
        try? apply(activeConfig)
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func registerSlot(_ slot: HotkeySlot, binding: HotkeyBinding) throws {
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: slot.rawValue)
        let status = RegisterEventHotKey(
            binding.keyCode,
            binding.modifiers.carbonFlags,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let validRef = ref else {
            throw Option1Error.hotkeyRegistrationFailed("快捷键 \(binding.displayString) 注册失败（可能已被占用）")
        }
        hotKeyRefs[slot] = validRef
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let userData = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            Self.carbonHotKeyHandler,
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )
    }

    private func dispatchHotKey(id: UInt32) {
        guard !isSuspended, let slot = HotkeySlot(rawValue: id) else { return }
        onTrigger?(slot)
    }

    private static let carbonHotKeyHandler: EventHandlerUPP = { _, event, userData in
        guard let event, let userData else { return noErr }
        var hotKeyID = EventHotKeyID()
        let status = GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )
        guard status == noErr, hotKeyID.signature == HotkeyManager.signature else {
            return noErr
        }
        let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
        let pressedID = hotKeyID.id
        Task { @MainActor in
            manager.dispatchHotKey(id: pressedID)
        }
        return noErr
    }
}
