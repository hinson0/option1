namespace Option1.Core;

public readonly record struct PointD(double X, double Y);

public readonly record struct RectD(double Left, double Top, double Width, double Height)
{
    public double Right => Left + Width;
    public double Bottom => Top + Height;
    public double MidX => Left + (Width / 2.0);
}

public static class WindowPlacement
{
    public static PointD ComputeHudPosition(
        HudPosition mode,
        RectD workArea,
        PointD cursor,
        double width,
        double height,
        double margin = 14.0)
    {
        if (mode == HudPosition.BottomCenter)
        {
            var x = Clamp(workArea.MidX - (width / 2.0), workArea.Left + margin, workArea.Right - width - margin);
            var y = Clamp(workArea.Bottom - height - 96.0, workArea.Top + margin, workArea.Bottom - height - margin);
            return new PointD(x, y);
        }

        var nearX = Clamp(cursor.X - (width / 2.0), workArea.Left + margin, workArea.Right - width - margin);
        var belowY = cursor.Y + 22.0;
        double nearY;
        if (belowY + height + margin <= workArea.Bottom)
        {
            nearY = belowY;
        }
        else
        {
            nearY = Clamp(cursor.Y - height - 22.0, workArea.Top + margin, workArea.Bottom - height - margin);
        }
        return new PointD(nearX, nearY);
    }

    public static PointD ComputeResultCardPosition(
        RectD workArea,
        PointD cursor,
        double width,
        double height,
        double margin = 14.0)
    {
        var x = Clamp(cursor.X - (width * 0.25), workArea.Left + margin, workArea.Right - width - margin);
        var preferredY = cursor.Y + 18.0;
        double y;
        if (preferredY + height + margin <= workArea.Bottom)
        {
            y = preferredY;
        }
        else
        {
            y = Clamp(cursor.Y - height - 18.0, workArea.Top + margin, workArea.Bottom - height - margin);
        }
        return new PointD(x, y);
    }

    public static double Clamp(double value, double min, double max)
    {
        if (max < min)
        {
            return min;
        }
        return Math.Min(Math.Max(value, min), max);
    }
}
