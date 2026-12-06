using System.Text.Json;
using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class HotkeyBindingTests
{
    [Fact]
    public void DefaultBindingsAreCtrl1AndCtrl2WithNoRepeatFlag()
    {
        Assert.Equal("Ctrl + 1", HotkeyBinding.DefaultInPlace.DisplayString);
        Assert.Equal("Ctrl+1", HotkeyBinding.DefaultInPlace.CompactDisplayString);
        Assert.Equal("Ctrl + 2", HotkeyBinding.DefaultPopup.DisplayString);
        Assert.Equal("Ctrl+2", HotkeyBinding.DefaultPopup.CompactDisplayString);
        Assert.Equal(0x0002u | 0x4000u, HotkeyBinding.DefaultInPlace.Modifiers.Win32FlagsWithNoRepeat());
    }

    [Fact]
    public void ValidationRejectsMissingModifierModifierOnlyAndDuplicates()
    {
        var noModifier = new HotkeyBinding(0x31, HotkeyModifiers.None);
        Assert.Equal(HotkeyValidationError.MissingModifier, noModifier.Validate());

        var modifierOnly = new HotkeyBinding(0x11, HotkeyModifiers.Control); // VK_CONTROL
        Assert.Equal(HotkeyValidationError.ModifierOnlyKey, modifierOnly.Validate());

        var duplicate = new HotkeyBinding(0x31, HotkeyModifiers.Control);
        Assert.Equal(HotkeyValidationError.DuplicateSlot, duplicate.Validate(HotkeyBinding.DefaultInPlace));

        var validAlt = new HotkeyBinding(0x31, HotkeyModifiers.Alt);
        Assert.Null(validAlt.Validate(HotkeyBinding.DefaultInPlace));
        Assert.Null(validAlt.Validate(null));
        Assert.Equal("Alt + 1", validAlt.DisplayString);
    }

    [Fact]
    public void ValidationChecksOtherBindingsAfterValidatingTheBinding()
    {
        HotkeyBinding[] otherSlots = [HotkeyBinding.DefaultInPlace, HotkeyBinding.DefaultPopup];
        Assert.Equal(HotkeyValidationError.DuplicateSlot, new HotkeyBinding(0x31, HotkeyModifiers.Control).Validate(otherSlots));
        Assert.Equal(HotkeyValidationError.DuplicateSlot, new HotkeyBinding(0x32, HotkeyModifiers.Control).Validate(otherSlots));
        Assert.Equal("快捷键与其他槽位重复", HotkeyValidationError.DuplicateSlot.Message());
        Assert.Null(new HotkeyBinding(0x41, HotkeyModifiers.Alt).Validate(otherSlots));

        var noModifier = new HotkeyBinding(0x31, HotkeyModifiers.None);
        Assert.Equal(HotkeyValidationError.MissingModifier, noModifier.Validate([noModifier]));

        var modifierOnly = new HotkeyBinding(0x11, HotkeyModifiers.Control);
        Assert.Equal(HotkeyValidationError.ModifierOnlyKey, modifierOnly.Validate([modifierOnly]));
    }

    [Fact]
    public void HotkeyConfigRoundTripsAndResetsBothSlots()
    {
        var config = new HotkeyConfig(
            new HotkeyBinding(0x41, HotkeyModifiers.Alt),
            new HotkeyBinding(0x42, HotkeyModifiers.Shift));

        var json = JsonSerializer.SerializeToElement(config);
        Assert.Equal(["inPlace", "popup"], json.EnumerateObject().Select(property => property.Name).Order());
        var decoded = Assert.IsType<HotkeyConfig>(json.Deserialize<HotkeyConfig>());
        Assert.Equal(config, decoded);
        Assert.Equal(new HotkeyConfig(HotkeyBinding.DefaultInPlace, HotkeyBinding.DefaultPopup), decoded.ResetToDefaults());
    }

    [Fact]
    public void MultiModifierOrderIsCanonical()
    {
        var binding = new HotkeyBinding(0x54, HotkeyModifiers.Win | HotkeyModifiers.Shift | HotkeyModifiers.Control | HotkeyModifiers.Alt);
        Assert.Equal("Ctrl + Alt + Shift + Win + T", binding.DisplayString);
    }
}
