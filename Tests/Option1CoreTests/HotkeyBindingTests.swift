import Foundation
import Testing
@testable import Option1Core

@Suite("HotkeyBindingTests")
struct HotkeyBindingTests {
    @Test("Default slots use Option+1 for in-place and Option+2 for popup")
    func defaultBindings() {
        let slots = HotkeyConfig.default
        #expect(slots.inPlace == HotkeyBinding(keyCode: 18, modifiers: [.option]))
        #expect(slots.inPlace.displayString == "⌥1")
        #expect(slots.popup == HotkeyBinding(keyCode: 19, modifiers: [.option]))
        #expect(slots.popup.displayString == "⌥2")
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

    @Test("Both validation overloads reject duplicates and accept distinct slots")
    func validatesSlotBindings() {
        let binding = HotkeyBinding.defaultInPlace
        #expect(binding.validate(against: binding) == .duplicateSlot)
        #expect(binding.validate(against: [binding]) == .duplicateSlot)
        #expect(binding.validate(against: .defaultPopup) == nil)
        #expect(binding.validate(against: [.defaultPopup]) == nil)
        #expect(HotkeyBinding.ValidationError.duplicateSlot.message == "快捷键与其他槽位重复")
    }

    @Test("Custom slots round-trip using only the new keys")
    func jsonRoundTripAndReset() throws {
        var config = HotkeyConfig(
            inPlace: HotkeyBinding(keyCode: 12, modifiers: [.option]),
            popup: HotkeyBinding(keyCode: 17, modifiers: [.control, .shift])
        )
        let data = try JSONEncoder().encode(config)
        let bindings = try JSONDecoder().decode([String: HotkeyBinding].self, from: data)
        #expect(bindings == ["inPlace": config.inPlace, "popup": config.popup])
        #expect(try JSONDecoder().decode(HotkeyConfig.self, from: data) == config)
        config.resetToDefaults()
        #expect(config == .default)
    }

    @Test("Legacy three-slot defaults discard Option+3")
    func migratesLegacyDefaults() throws {
        let json = """
        {
          "colloquial": { "keyCode": 18, "modifiers": 2 },
          "persona": { "keyCode": 19, "modifiers": 2 },
          "popup": { "keyCode": 20, "modifiers": 2 }
        }
        """
        #expect(try JSONDecoder().decode(HotkeyConfig.self, from: Data(json.utf8)) == .default)
    }

    @Test("Custom legacy two- and three-slot configs preserve the first two bindings", arguments: [false, true])
    func migratesCustomLegacyBindings(hasThirdSlot: Bool) throws {
        let thirdSlot = hasThirdSlot ? #", "popup": { "keyCode": 14, "modifiers": 1 }"# : ""
        let json = """
        {
          "colloquial": { "keyCode": 12, "modifiers": 2 },
          "persona": { "keyCode": 17, "modifiers": 12 }\(thirdSlot)
        }
        """
        let config = try JSONDecoder().decode(HotkeyConfig.self, from: Data(json.utf8))
        #expect(config.inPlace == HotkeyBinding(keyCode: 12, modifiers: [.option]))
        #expect(config.popup == HotkeyBinding(keyCode: 17, modifiers: [.control, .shift]))
    }

    @Test("Only the presence of inPlace selects the new schema, even when null")
    func schemaSelectionAndFallbacks() throws {
        func decode(_ json: String) throws -> HotkeyConfig {
            try JSONDecoder().decode(HotkeyConfig.self, from: Data(json.utf8))
        }
        let custom = HotkeyBinding(keyCode: 12, modifiers: [.option])
        let binding = #"{"keyCode":12,"modifiers":2}"#
        #expect(try decode(#"{"inPlace":null,"colloquial":\#(binding),"popup":\#(binding)}"#)
            == HotkeyConfig(popup: custom))
        #expect(try decode(#"{"inPlace":\#(binding),"persona":\#(binding)}"#)
            == HotkeyConfig(inPlace: custom))
        #expect(try decode(#"{"inPlace":\#(binding),"popup":{"keyCode":17,"modifiers":0}}"#)
            == HotkeyConfig(inPlace: custom))
        #expect(try decode(#"{"persona":false,"popup":\#(binding)}"#) == .default)
        #expect(try decode(#"{"popup":\#(binding)}"#) == .default)
    }
}
