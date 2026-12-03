import Foundation
import Testing
@testable import Option1Core

@Suite("HotkeyBindingTests")
struct HotkeyBindingTests {
    @Test("Default bindings map to Option+1 and Option+2 with readable symbols")
    func defaultBindings() {
        #expect(HotkeyBinding.defaultColloquial.keyCode == 18)
        #expect(HotkeyBinding.defaultColloquial.modifiers == [.option])
        #expect(HotkeyBinding.defaultColloquial.displayString == "⌥1")

        #expect(HotkeyBinding.defaultPersona.keyCode == 19)
        #expect(HotkeyBinding.defaultPersona.modifiers == [.option])
        #expect(HotkeyBinding.defaultPersona.displayString == "⌥2")
    }

    @Test("Display string formats modifiers in macOS canonical order and maps letters")
    func displayStringFormatting() {
        let ctrlShiftT = HotkeyBinding(keyCode: 17, modifiers: [.shift, .control])
        #expect(ctrlShiftT.displayString == "⌃⇧T")

        let cmdOptE = HotkeyBinding(keyCode: 14, modifiers: [.command, .option])
        #expect(cmdOptE.displayString == "⌥⌘E")
    }

    @Test("Validation rejects bindings without any modifier")
    func rejectsMissingModifier() {
        let bareKey = HotkeyBinding(keyCode: 18, modifiers: [])
        #expect(bareKey.validate() == .missingModifier)
    }

    @Test("Validation rejects modifier-only key codes")
    func rejectsModifierOnlyKey() {
        let optionKey = HotkeyBinding(keyCode: 58, modifiers: [.option])
        #expect(optionKey.validate() == .modifierOnlyKey)
    }

    @Test("Validation rejects duplicate binding across slot 1 and slot 2")
    func rejectsDuplicateSlots() {
        let slot1 = HotkeyBinding.defaultColloquial
        let slot2 = HotkeyBinding.defaultColloquial
        #expect(slot2.validate(against: slot1) == .duplicateSlot)
    }

    @Test("Validation accepts distinct modifier+key bindings")
    func acceptsValidDistinctBindings() {
        #expect(HotkeyBinding.defaultColloquial.validate(against: .defaultPersona) == nil)
    }

    @Test("HotkeyConfig encodes and decodes cleanly and supports reset to defaults")
    func jsonRoundTripAndReset() throws {
        var config = HotkeyConfig(
            colloquial: HotkeyBinding(keyCode: 12, modifiers: [.option]), // ⌥Q
            persona: HotkeyBinding(keyCode: 17, modifiers: [.control, .shift]) // ⌃⇧T
        )
        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(HotkeyConfig.self, from: data)
        #expect(decoded == config)

        config.resetToDefaults()
        #expect(config == .default)
    }
}
