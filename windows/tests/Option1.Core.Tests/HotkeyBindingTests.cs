using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class HotkeyBindingTests
{
    [Fact]
    public void DefaultBindingsAreCtrl1AndCtrl2WithNoRepeatFlag()
    {
        Assert.Equal("Ctrl + 1", HotkeyBinding.DefaultColloquial.DisplayString);
        Assert.Equal("Ctrl+1", HotkeyBinding.DefaultColloquial.CompactDisplayString);
        Assert.Equal("Ctrl + 2", HotkeyBinding.DefaultPersona.DisplayString);
        Assert.Equal("Ctrl+2", HotkeyBinding.DefaultPersona.CompactDisplayString);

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
        Assert.Equal("Alt + 1", validAlt.DisplayString);
    }

    [Fact]
    public void MultiModifierOrderIsCanonical()
    {
        var binding = new HotkeyBinding(0x54, HotkeyModifiers.Win | HotkeyModifiers.Shift | HotkeyModifiers.Control | HotkeyModifiers.Alt);
        Assert.Equal("Ctrl + Alt + Shift + Win + T", binding.DisplayString);
    }
}
