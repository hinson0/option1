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
    private var activeConfig: HotkeyConfig?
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
        let (bindings, validationErrors) = validatedBindings(in: newConfig)
        if previousConfig != nil,
           let error = validationErrors.first(where: { $0 == .duplicateSlot }) ?? validationErrors.first {
            throw Option1Error.hotkeyRegistrationFailed(error.message)
        }

        if isSuspended {
            activeConfig = newConfig
            return
        }

        unregisterAll()
        let registrationErrors = registerBindings(bindings, stopOnFailure: previousConfig != nil)
        if let previousConfig, let error = registrationErrors.first {
            unregisterAll()
            _ = registerBindings(validatedBindings(in: previousConfig).bindings)
            throw Option1Error.hotkeyRegistrationFailed(error)
        }

        // Keep successful startup registrations even when other slots fail.
        activeConfig = newConfig
        let errors = validationErrors.map(\.message) + registrationErrors
        if !errors.isEmpty {
            throw Option1Error.hotkeyRegistrationFailed(errors.joined(separator: "；"))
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
        if let activeConfig {
            _ = registerBindings(validatedBindings(in: activeConfig).bindings)
        }
    }

    func unregisterAll() {
        for (_, ref) in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
    }

    private func validatedBindings(in config: HotkeyConfig)
        -> (bindings: [(HotkeySlot, HotkeyBinding)], errors: [HotkeyBinding.ValidationError]) {
        var bindings: [(HotkeySlot, HotkeyBinding)] = []
        var seen = Set<HotkeyBinding>()
        var errors: [HotkeyBinding.ValidationError] = []
        for slot in HotkeySlot.allCases {
            var binding = config[keyPath: slot.bindingKeyPath]
            // Match the modifiers that Carbon actually registers.
            binding.modifiers.formIntersection([.command, .option, .control, .shift])
            if let error = binding.validate() {
                errors.append(error)
            } else if seen.insert(binding).inserted {
                bindings.append((slot, binding))
            } else {
                errors.append(.duplicateSlot)
            }
        }
        return (bindings, errors)
    }

    private func registerBindings(_ bindings: [(HotkeySlot, HotkeyBinding)], stopOnFailure: Bool = false) -> [String] {
        var errors: [String] = []
        for (slot, binding) in bindings {
            if !registerSlot(slot, binding: binding) {
                errors.append("快捷键 \(binding.displayString) 注册失败（可能已被占用）")
                if stopOnFailure { break }
            }
        }
        return errors
    }

    private func registerSlot(_ slot: HotkeySlot, binding: HotkeyBinding) -> Bool {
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
        guard status == noErr, let validRef = ref else { return false }
        hotKeyRefs[slot] = validRef
        return true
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
