using Hangline.Core;

namespace Hangline.Capture;

/// <summary>
/// Where Hangline's own captures and clipboard images land. Screenshots saved
/// here are the ones the corner cross sends to the Recycle Bin — a file from
/// somewhere else is only taken off the line, never deleted.
/// </summary>
public static class Inbox
{
    public static string Root { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Hangline");

    public static string Folder { get; } = Path.Combine(Root, "Screenshots");

    public static string ClipboardFolder { get; } = Path.Combine(Root, "Clipboard");

    public static void Ensure() => Directory.CreateDirectory(Folder);

    public static void EnsureClipboard() => Directory.CreateDirectory(ClipboardFolder);

    public static bool IsInInbox(string path) => FileKind.IsInside(path, Folder) || FileKind.IsInside(path, ClipboardFolder);

    /// The name shown in the menu and the folder tip.
    public static string DisplayName => "Hangline";

}
