using System.Runtime.CompilerServices;
using System.Text.Json.Serialization;

namespace Option1.Core;

[Flags]
public enum HotkeyModifiers : uint
{
    None = 0,
    Alt = 0x0001,
    Control = 0x0002,
    Shift = 0x0004,
    Win = 0x0008
}

public static class HotkeyModifiersExtensions
{
    public const uint ModNoRepeat = 0x4000;

    public static uint Win32FlagsWithNoRepeat(this HotkeyModifiers modifiers) =>
        (uint)modifiers | ModNoRepeat;

    /// <summary>
    /// Canonical Windows display order: Ctrl, Alt, Shift, Win.
    /// </summary>
    public static IReadOnlyList<string> DisplayTokens(this HotkeyModifiers modifiers)
    {
        var tokens = new List<string>(4);
        if (modifiers.HasFlag(HotkeyModifiers.Control)) tokens.Add("Ctrl");
        if (modifiers.HasFlag(HotkeyModifiers.Alt)) tokens.Add("Alt");
        if (modifiers.HasFlag(HotkeyModifiers.Shift)) tokens.Add("Shift");
        if (modifiers.HasFlag(HotkeyModifiers.Win)) tokens.Add("Win");
        return tokens;
    }
}

public enum HotkeyValidationError
{
    MissingModifier,
    ModifierOnlyKey,
    DuplicateSlot
}

public static class HotkeyValidationErrorExtensions
{
    public static string Message(this HotkeyValidationError error) => error switch
    {
        HotkeyValidationError.MissingModifier => "快捷键必须包含至少一个修饰键（Ctrl/Alt/Shift/Win）",
        HotkeyValidationError.ModifierOnlyKey => "请按下修饰键 + 一个主键",
        HotkeyValidationError.DuplicateSlot => "快捷键与其他槽位重复",
        _ => "快捷键无效"
    };
}

public sealed record HotkeyBinding(
    [property: JsonPropertyName("virtualKeyCode")] uint VirtualKeyCode,
    [property: JsonPropertyName("modifiers")] HotkeyModifiers Modifiers)
{
    /// <summary>
    /// Ctrl+1 (VK_1 = 0x31)
    /// </summary>
    public static HotkeyBinding DefaultColloquial { get; } = new(0x31, HotkeyModifiers.Control);

    /// <summary>
    /// Ctrl+2 (VK_2 = 0x32)
    /// </summary>
    public static HotkeyBinding DefaultPersona { get; } = new(0x32, HotkeyModifiers.Control);

    /// <summary>
    /// Ctrl+3 (VK_3 = 0x33)
    /// </summary>
    public static HotkeyBinding DefaultPopup { get; } = new(0x33, HotkeyModifiers.Control);

    private static readonly HashSet<uint> ModifierVirtualKeys =
    [
        0x10, // VK_SHIFT
        0x11, // VK_CONTROL
        0x12, // VK_MENU (Alt)
        0x5B, // VK_LWIN
        0x5C, // VK_RWIN
        0xA0, // VK_LSHIFT
        0xA1, // VK_RSHIFT
        0xA2, // VK_LCONTROL
        0xA3, // VK_RCONTROL
        0xA4, // VK_LMENU
        0xA5  // VK_RMENU
    ];

    private static readonly Dictionary<uint, string> KeyNames = BuildKeyNames();

    public HotkeyValidationError? Validate(HotkeyBinding? other = null) =>
        Validate(other is null ? [] : [other]);

    // Keep existing Validate(null) calls bound to the single-slot overload.
    [OverloadResolutionPriority(-1)]
    public HotkeyValidationError? Validate(IEnumerable<HotkeyBinding> others)
    {
        if (Modifiers == HotkeyModifiers.None)
        {
            return HotkeyValidationError.MissingModifier;
        }
        if (VirtualKeyCode == 0 || ModifierVirtualKeys.Contains(VirtualKeyCode))
        {
            return HotkeyValidationError.ModifierOnlyKey;
        }
        if (others.Any(other => other == this))
        {
            return HotkeyValidationError.DuplicateSlot;
        }
        return null;
    }

    public string DisplayString
    {
        get
        {
            var tokens = Modifiers.DisplayTokens();
            var key = KeyDisplayName(VirtualKeyCode);
            return tokens.Count == 0 ? key : $"{string.Join(" + ", tokens)} + {key}";
        }
    }

    public string CompactDisplayString
    {
        get
        {
            var tokens = Modifiers.DisplayTokens();
            var key = KeyDisplayName(VirtualKeyCode);
            return tokens.Count == 0 ? key : $"{string.Join("+", tokens)}+{key}";
        }
    }

    public static string KeyDisplayName(uint vk) =>
        KeyNames.TryGetValue(vk, out var name) ? name : $"Key0x{vk:X2}";

    private static Dictionary<uint, string> BuildKeyNames()
    {
        var map = new Dictionary<uint, string>
        {
            [0x08] = "Backspace",
            [0x09] = "Tab",
            [0x0D] = "Enter",
            [0x1B] = "Esc",
            [0x20] = "Space",
            [0x25] = "←",
            [0x26] = "↑",
            [0x27] = "→",
            [0x28] = "↓",
            [0x2D] = "Insert",
            [0x2E] = "Delete",
            [0x24] = "Home",
            [0x23] = "End",
            [0x21] = "PageUp",
            [0x22] = "PageDown",
            [0xBA] = ";",
            [0xBB] = "=",
            [0xBC] = ",",
            [0xBD] = "-",
            [0xBE] = ".",
            [0xBF] = "/",
            [0xC0] = "`",
            [0xDB] = "[",
            [0xDC] = "\\",
            [0xDD] = "]",
            [0xDE] = "'"
        };

        for (uint d = 0; d <= 9; d++)
        {
            map[0x30 + d] = d.ToString();
            map[0x60 + d] = $"Num{d}";
        }
        for (uint i = 0; i < 26; i++)
        {
            map[0x41 + i] = ((char)('A' + i)).ToString();
        }
        for (uint f = 1; f <= 12; f++)
        {
            map[0x70 + (f - 1)] = $"F{f}";
        }
        return map;
    }
}

public sealed record HotkeyConfig(
    [property: JsonPropertyName("colloquial")] HotkeyBinding Colloquial,
    [property: JsonPropertyName("persona")] HotkeyBinding Persona,
    [property: JsonPropertyName("popup")] HotkeyBinding Popup)
{
    public HotkeyConfig()
        : this(HotkeyBinding.DefaultColloquial, HotkeyBinding.DefaultPersona)
    {
    }

    public HotkeyConfig(HotkeyBinding Colloquial, HotkeyBinding Persona)
        : this(Colloquial, Persona, HotkeyBinding.DefaultPopup)
    {
    }

    public static HotkeyConfig Default { get; } = new();

    public HotkeyConfig ResetToDefaults() => Default;
}
