namespace Hangline.Core;

/// Clipboard content that can become a first-class card.
public enum ClipboardCardKind
{
    None,
    Text,
    Link,
}

/// Pure clipboard classification. Reading and saving the clipboard stay outside Core.
public static class ClipboardCard
{
    public const int MaxChars = 100_000;

    public static ClipboardCardKind KindOf(string? text, bool notesEnabled, bool linksEnabled)
    {
        if (string.IsNullOrWhiteSpace(text) || text.Length > MaxChars) return ClipboardCardKind.None;
        if (LinkAddress(text) is not null) return linksEnabled ? ClipboardCardKind.Link : ClipboardCardKind.None;
        return notesEnabled ? ClipboardCardKind.Text : ClipboardCardKind.None;
    }

    public static bool Accepts(string? text, bool notesEnabled, bool linksEnabled) =>
        KindOf(text, notesEnabled, linksEnabled) is not ClipboardCardKind.None;

    /// A link card accepts exactly one public HTTP(S) URL, with no credentials or whitespace.
    public static string? LinkAddress(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return null;
        string value = text.Trim();
        if (value.Any(char.IsWhiteSpace) || value.Contains("\r") || value.Contains("\n")) return null;
        if (!(value.StartsWith("https://", StringComparison.OrdinalIgnoreCase) ||
              value.StartsWith("http://", StringComparison.OrdinalIgnoreCase))) return null;
        string rest = value[(value.IndexOf("://", StringComparison.Ordinal) + 3)..];
        int end = rest.IndexOfAny(['/','?','#']);
        string authority = end >= 0 ? rest[..end] : rest;
        if (authority.Length == 0 || authority.Contains('@') || authority.StartsWith(':') || authority.EndsWith(':')) return null;
        return value;
    }

    /// Clipboard formats with an actual file or image win over source text.
    public static ClipboardSource Source(bool allowed, bool files, bool image, bool text)
    {
        if (!allowed) return ClipboardSource.None;
        if (files) return ClipboardSource.Files;
        if (image) return ClipboardSource.Image;
        return text ? ClipboardSource.Text : ClipboardSource.None;
    }
}

public enum ClipboardSource
{
    None,
    Files,
    Image,
    Text,
}
