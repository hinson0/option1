import Foundation
import Testing
@testable import Option1Core

@Suite("HotkeyBindingTests")
struct HotkeyBindingTests {
    @Test("Default bindings map to Option+1, Option+2, and Option+3 with readable symbols")
    func defaultBindings() {
        #expect(HotkeyBinding.defaultColloquial.keyCode == 18)
        #expect(HotkeyBinding.defaultColloquial.modifiers == [.option])
        #expect(HotkeyBinding.defaultColloquial.displayString == "⌥1")

        #expect(HotkeyBinding.defaultPersona.keyCode == 19)
        #expect(HotkeyBinding.defaultPersona.modifiers == [.option])
        #expect(HotkeyBinding.defaultPersona.displayString == "⌥2")

        #expect(HotkeyBinding.defaultPopup.keyCode == 20)
        #expect(HotkeyBinding.defaultPopup.modifiers == [.option])
        #expect(HotkeyBinding.defaultPopup.displayString == "⌥3")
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

    @Test("Validation checks both other slots and accepts three distinct bindings")
    func validatesAgainstMultipleSlots() {
        let colloquial = HotkeyBinding.defaultColloquial
        let persona = HotkeyBinding.defaultPersona
        let popup = HotkeyBinding.defaultPopup

        #expect(popup.validate(against: [popup, persona]) == .duplicateSlot)
        #expect(popup.validate(against: [colloquial, popup]) == .duplicateSlot)
        #expect(popup.validate(against: [colloquial, persona]) == nil)
        #expect(HotkeyBinding.ValidationError.duplicateSlot.message == "快捷键与其他槽位重复")
    }

    @Test("HotkeyConfig round-trips all three custom slots and supports reset")
    func jsonRoundTripAndReset() throws {
        var config = HotkeyConfig(
            colloquial: HotkeyBinding(keyCode: 12, modifiers: [.option]), // ⌥Q
            persona: HotkeyBinding(keyCode: 17, modifiers: [.control, .shift]), // ⌃⇧T
            popup: HotkeyBinding(keyCode: 14, modifiers: [.command, .option]) // ⌥⌘E
        )
        let data = try JSONEncoder().encode(config)
        let decoded = try JSONDecoder().decode(HotkeyConfig.self, from: data)
        #expect(decoded == config)

        config.resetToDefaults()
        #expect(config == .default)
        #expect(config.popup == .defaultPopup)
    }

    @Test("Legacy two-slot JSON preserves custom bindings and fills in the popup default")
    func decodesLegacyTwoSlotConfig() throws {
        let json = """
        {
          "colloquial": { "keyCode": 12, "modifiers": 2 },
          "persona": { "keyCode": 17, "modifiers": 12 }
        }
        """
        let config = try JSONDecoder().decode(HotkeyConfig.self, from: Data(json.utf8))

        #expect(config.colloquial == HotkeyBinding(keyCode: 12, modifiers: [.option]))
        #expect(config.persona == HotkeyBinding(keyCode: 17, modifiers: [.control, .shift]))
        #expect(config.popup == .defaultPopup)
    }

    @Test("Invalid hotkey values fall back independently of valid slots")
    func invalidSlotsFallBackIndependently() throws {
        let json = """
        {
          "colloquial": { "keyCode": 12, "modifiers": 2 },
          "persona": { "keyCode": 17, "modifiers": 0 },
          "popup": { "keyCode": "invalid", "modifiers": 2 }
        }
        """
        let config = try JSONDecoder().decode(HotkeyConfig.self, from: Data(json.utf8))

        #expect(config.colloquial == HotkeyBinding(keyCode: 12, modifiers: [.option]))
        #expect(config.persona == .defaultPersona)
        #expect(config.popup == .defaultPopup)
    }
}
