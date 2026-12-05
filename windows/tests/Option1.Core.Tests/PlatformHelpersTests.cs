using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class PlatformHelpersTests
{
    [Fact]
    public void WindowPlacementPositionsBottomCenterAndClampsNearCursor()
    {
        var screen = new RectD(0, 0, 1920, 1040);

        var bottom = WindowPlacement.ComputeHudPosition(HudPosition.BottomCenter, screen, new PointD(200, 200), 220, 36);
        Assert.Equal(850, bottom.X);
        Assert.Equal(908, bottom.Y);

        var topEdge = WindowPlacement.ComputeHudPosition(HudPosition.NearCursor, screen, new PointD(10, 10), 220, 36);
        Assert.Equal(14, topEdge.X);
        Assert.Equal(32, topEdge.Y);

        var bottomRight = WindowPlacement.ComputeHudPosition(HudPosition.NearCursor, screen, new PointD(1915, 1030), 220, 36);
        Assert.Equal(1920 - 220 - 14, bottomRight.X);
        Assert.Equal(1030 - 36 - 22, bottomRight.Y);

        var card = WindowPlacement.ComputeResultCardPosition(screen, new PointD(1850, 950), 412, 240);
        Assert.Equal(1920 - 412 - 14, card.X);
        Assert.Equal(950 - 240 - 18, card.Y);
    }

    [Fact]
    public void ReadOnlyClassifierIdentifiesPasswordReadOnlyAndEditableTargets()
    {
        Assert.Equal(
            FocusedTargetKind.Password,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(true, false, true, false, null, "Edit", true, true)));

        Assert.Equal(
            FocusedTargetKind.Editable,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(false, false, true, true, false, "Edit", true, true)));

        Assert.Equal(
            FocusedTargetKind.ReadOnly,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(false, true, true, true, true, "Edit", true, true)));

        Assert.Equal(
            FocusedTargetKind.ReadOnly,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(false, null, false, true, true, "Document", true, true)));

        Assert.Equal(
            FocusedTargetKind.Editable,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(false, null, false, true, false, "Document", true, true)));

        Assert.Equal(
            FocusedTargetKind.ReadOnly,
            ReadOnlyClassifier.Classify(new FocusedElementSignals(false, null, false, false, null, "Text", false, true)));
    }
}
