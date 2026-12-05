namespace Option1.Core;

public sealed class SemanticVersion : IComparable<SemanticVersion>, IEquatable<SemanticVersion>
{
    public int Major { get; }
    public int Minor { get; }
    public int Patch { get; }
    public string? Prerelease { get; }

    public SemanticVersion(int major, int minor, int patch, string? prerelease = null)
    {
        Major = major;
        Minor = minor;
        Patch = patch;
        Prerelease = string.IsNullOrWhiteSpace(prerelease) ? null : prerelease.Trim();
    }

    public static SemanticVersion? TryParse(string? raw)
    {
        if (string.IsNullOrWhiteSpace(raw))
        {
            return null;
        }

        var trimmed = raw.Trim();
        if (trimmed.StartsWith('v') || trimmed.StartsWith('V'))
        {
            trimmed = trimmed[1..];
        }

        var plusIndex = trimmed.IndexOf('+');
        if (plusIndex >= 0)
        {
            trimmed = trimmed[..plusIndex];
        }

        string corePart;
        string? prereleasePart = null;
        var dashIndex = trimmed.IndexOf('-');
        if (dashIndex >= 0)
        {
            corePart = trimmed[..dashIndex];
            prereleasePart = trimmed[(dashIndex + 1)..];
            if (string.IsNullOrEmpty(prereleasePart))
            {
                return null;
            }
        }
        else
        {
            corePart = trimmed;
        }

        if (string.IsNullOrEmpty(corePart))
        {
            return null;
        }

        var segments = corePart.Split('.');
        if (segments.Length is < 1 or > 3)
        {
            return null;
        }

        var numbers = new int[3];
        for (var i = 0; i < segments.Length; i++)
        {
            if (string.IsNullOrEmpty(segments[i]) ||
                !segments[i].All(char.IsAsciiDigit) ||
                !int.TryParse(segments[i], out var value) ||
                value < 0)
            {
                return null;
            }
            numbers[i] = value;
        }

        return new SemanticVersion(numbers[0], numbers[1], numbers[2], prereleasePart);
    }

    public string DisplayString => $"v{ToString()}";

    public override string ToString() =>
        Prerelease is null
            ? $"{Major}.{Minor}.{Patch}"
            : $"{Major}.{Minor}.{Patch}-{Prerelease}";

    public int CompareTo(SemanticVersion? other)
    {
        if (other is null) return 1;

        var c = Major.CompareTo(other.Major);
        if (c != 0) return c;
        c = Minor.CompareTo(other.Minor);
        if (c != 0) return c;
        c = Patch.CompareTo(other.Patch);
        if (c != 0) return c;

        return (Prerelease, other.Prerelease) switch
        {
            (null, null) => 0,
            (null, not null) => 1,
            (not null, null) => -1,
            (not null, not null) => ComparePrerelease(Prerelease, other.Prerelease)
        };
    }

    private static int ComparePrerelease(string left, string right)
    {
        var lParts = left.Split('.');
        var rParts = right.Split('.');
        var count = Math.Min(lParts.Length, rParts.Length);
        for (var i = 0; i < count; i++)
        {
            var l = lParts[i];
            var r = rParts[i];
            var lIsNum = int.TryParse(l, out var lNum) && l.All(char.IsAsciiDigit);
            var rIsNum = int.TryParse(r, out var rNum) && r.All(char.IsAsciiDigit);
            if (lIsNum && rIsNum)
            {
                var cmp = lNum.CompareTo(rNum);
                if (cmp != 0) return cmp;
            }
            else if (lIsNum != rIsNum)
            {
                // SemVer 2.0: numeric identifiers always have lower precedence than non-numeric
                return lIsNum ? -1 : 1;
            }
            else
            {
                var cmp = string.CompareOrdinal(l, r);
                if (cmp != 0) return cmp;
            }
        }
        return lParts.Length.CompareTo(rParts.Length);
    }

    public bool Equals(SemanticVersion? other) => other is not null && CompareTo(other) == 0;
    public override bool Equals(object? obj) => obj is SemanticVersion other && Equals(other);
    public override int GetHashCode() => HashCode.Combine(Major, Minor, Patch, Prerelease);

    public static bool operator <(SemanticVersion left, SemanticVersion right) => left.CompareTo(right) < 0;
    public static bool operator >(SemanticVersion left, SemanticVersion right) => left.CompareTo(right) > 0;
    public static bool operator <=(SemanticVersion left, SemanticVersion right) => left.CompareTo(right) <= 0;
    public static bool operator >=(SemanticVersion left, SemanticVersion right) => left.CompareTo(right) >= 0;
    public static bool operator ==(SemanticVersion? left, SemanticVersion? right) => Equals(left, right);
    public static bool operator !=(SemanticVersion? left, SemanticVersion? right) => !Equals(left, right);
}
