namespace Option1.Core;

public enum FocusedTargetKind
{
    Password,
    ReadOnly,
    Editable
}

public sealed record FocusedElementSignals(
    bool IsPassword,
    bool? IsValueReadOnly,
    bool HasValuePattern,
    bool HasTextPattern,
    bool? IsTextReadOnly,
    string ControlTypeName,
    bool IsKeyboardFocusable,
    bool IsEnabled);

public static class ReadOnlyClassifier
{
    private static readonly HashSet<string> DefinitelyReadOnlyControlTypes = new(StringComparer.OrdinalIgnoreCase)
    {
        "Text",
        "Hyperlink",
        "ListItem",
        "DataItem",
        "TreeItem",
        "Image",
        "Button",
        "Header",
        "Pane",
        "Window",
        "Group",
        "Custom",
        "MenuItem",
        "TabItem"
    };

    public static FocusedTargetKind Classify(FocusedElementSignals signals)
    {
        if (signals.IsPassword)
        {
            return FocusedTargetKind.Password;
        }

        if (!signals.IsEnabled)
        {
            return FocusedTargetKind.ReadOnly;
        }

        if (signals.HasValuePattern && signals.IsValueReadOnly == true)
        {
            return FocusedTargetKind.ReadOnly;
        }

        if (signals.IsTextReadOnly == true)
        {
            return FocusedTargetKind.ReadOnly;
        }

        var controlType = signals.ControlTypeName ?? string.Empty;
        if (string.Equals(controlType, "Edit", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(controlType, "ComboBox", StringComparison.OrdinalIgnoreCase))
        {
            return FocusedTargetKind.Editable;
        }

        if (string.Equals(controlType, "Document", StringComparison.OrdinalIgnoreCase))
        {
            if (signals.IsTextReadOnly == false)
            {
                return FocusedTargetKind.Editable;
            }
            if (signals.HasValuePattern && signals.IsValueReadOnly == false)
            {
                return FocusedTargetKind.Editable;
            }
            return FocusedTargetKind.ReadOnly;
        }

        if (DefinitelyReadOnlyControlTypes.Contains(controlType))
        {
            if (signals.HasValuePattern && signals.IsValueReadOnly == false)
            {
                return FocusedTargetKind.Editable;
            }
            return FocusedTargetKind.ReadOnly;
        }

        if (signals.IsTextReadOnly == false || (signals.HasValuePattern && signals.IsValueReadOnly == false))
        {
            return FocusedTargetKind.Editable;
        }

        return signals.IsKeyboardFocusable ? FocusedTargetKind.Editable : FocusedTargetKind.ReadOnly;
    }
}
