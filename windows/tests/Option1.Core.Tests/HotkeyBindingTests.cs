using System.Text.Json;
using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class HotkeyBindingTests
{
    [Fact]
    public void DefaultBindingsAreCtrl1Ctrl2AndCtrl3WithNoRepeatFlag()
    {
        Assert.Equal("Ctrl + 1", HotkeyBinding.DefaultColloquial.DisplayString);
        Assert.Equal("Ctrl+1", HotkeyBinding.DefaultColloquial.CompactDisplayString);
        Assert.Equal("Ctrl + 2", HotkeyBinding.DefaultPersona.DisplayString);
        Assert.Equal("Ctrl+2", HotkeyBinding.DefaultPersona.CompactDisplayString);
        Assert.Equal(0x33u, HotkeyBinding.DefaultPopup.VirtualKeyCode);
        Assert.Equal(HotkeyModifiers.Control, HotkeyBinding.DefaultPopup.Modifiers);
        Assert.Equal("Ctrl+3", HotkeyBinding.DefaultPopup.CompactDisplayString);

        Assert.Equal(0x0002u | 0x4000u, HotkeyBinding.DefaultColloquial.Modifiers.Win32FlagsWithNoRepeat());
    }

    [Fact]
    public void ValidationRejectsMissingModifierModifierOnlyAndDuplicates()
    {
        var noModifier = new HotkeyBinding(0x31, HotkeyModifiers.None);
        Assert.Equal(HotkeyValidationError.MissingModifier, noModifier.Validate());

        var modifierOnly = new HotkeyBinding(0x11, HotkeyModifiers.Control); // VK_CONTROL
        Assert.Equal(HotkeyValidationError.ModifierOnlyKey, modifierOnly.Validate());

        var duplicate = new HotkeyBinding(0x31, HotkeyModifiers.Control);
        Assert.Equal(HotkeyValidationError.DuplicateSlot, duplicate.Validate(HotkeyBinding.DefaultColloquial));

        var validAlt = new HotkeyBinding(0x31, HotkeyModifiers.Alt);
        Assert.Null(validAlt.Validate(HotkeyBinding.DefaultColloquial));
        Assert.Null(validAlt.Validate(null));
        Assert.Equal("Alt + 1", validAlt.DisplayString);
    }

    [Fact]
    public void ValidationChecksBothOtherSlotsAfterValidatingTheBinding()
    {
        HotkeyBinding[] otherSlots = [HotkeyBinding.DefaultColloquial, HotkeyBinding.DefaultPersona];
        Assert.Equal(HotkeyValidationError.DuplicateSlot, new HotkeyBinding(0x31, HotkeyModifiers.Control).Validate(otherSlots));
        Assert.Equal(HotkeyValidationError.DuplicateSlot, new HotkeyBinding(0x32, HotkeyModifiers.Control).Validate(otherSlots));
        Assert.Equal("快捷键与其他槽位重复", HotkeyValidationError.DuplicateSlot.Message());
        Assert.Null(HotkeyBinding.DefaultPopup.Validate(otherSlots));

        var noModifier = new HotkeyBinding(0x31, HotkeyModifiers.None);
        Assert.Equal(HotkeyValidationError.MissingModifier, noModifier.Validate([noModifier]));

        var modifierOnly = new HotkeyBinding(0x11, HotkeyModifiers.Control);
        Assert.Equal(HotkeyValidationError.ModifierOnlyKey, modifierOnly.Validate([modifierOnly]));
    }

    [Fact]
    public void HotkeyConfigRoundTripsAndResetsAllThreeSlots()
    {
        var colloquial = new HotkeyBinding(0x41, HotkeyModifiers.Alt);
        var persona = new HotkeyBinding(0x42, HotkeyModifiers.Shift);
        var popup = new HotkeyBinding(0x43, HotkeyModifiers.Win);
        var config = new HotkeyConfig(colloquial, persona, popup);

        var decoded = Assert.IsType<HotkeyConfig>(JsonSerializer.Deserialize<HotkeyConfig>(JsonSerializer.Serialize(config)));
        Assert.Equal(config, decoded);

        var defaults = new HotkeyConfig();
        Assert.Equal(HotkeyBinding.DefaultColloquial, defaults.Colloquial);
        Assert.Equal(HotkeyBinding.DefaultPersona, defaults.Persona);
        Assert.Equal(HotkeyBinding.DefaultPopup, defaults.Popup);
        Assert.Equal(defaults, decoded.ResetToDefaults());
        Assert.Equal(config with { Popup = HotkeyBinding.DefaultPopup }, new HotkeyConfig(colloquial, persona));
    }

    [Fact]
    public void MultiModifierOrderIsCanonical()
    {
        var binding = new HotkeyBinding(0x54, HotkeyModifiers.Win | HotkeyModifiers.Shift | HotkeyModifiers.Control | HotkeyModifiers.Alt);
        Assert.Equal("Ctrl + Alt + Shift + Win + T", binding.DisplayString);
    }
}
