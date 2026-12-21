using System.Diagnostics;
using Hangline.Capture;

namespace Hangline.Shell;

/// <summary>
/// Everything the tray menu can ask for, in one place, so the menu builder stays
/// declarative and the actions stay testable by hand.
/// </summary>
public sealed partial class AppServices
{
    /// Never throw while building a menu: a tray app that dies because one
    /// readout has no source yet is worse than a readout that says "—".
    public string ShortcutDisplayFor(string name) => Keys is null ? "—" : Keys.Current(name).Display;

    public string ShortcutDisplay => ShortcutDisplayFor(Toggle);

    public void ToggleLine()
    {
        if (Line is null) return;
        Line.Toggle();
        Tray.RebuildMenu();
    }

    public void SetInboxEnabled(bool on)
    {
        Settings.InboxEnabled = on;
        Save();
        Watchers?.Apply();
        ApplySnapshotKey();
    }

    /// The three "when to bring the line down" switches all land here.
    public void ApplyRevealToggles()
    {
        Save();
        ApplyRevealSettings();
    }

    public void SetClipboardEnabled(bool on)
    {
        Settings.ClipboardEnabled = on;
        UpdateClipboardWatcher();
        Save();
        Tray.RefreshIcon();
    }

    public void SetClipboardTextEnabled(bool on)
    {
        Settings.ClipboardTextEnabled = on;
        UpdateClipboardWatcher();
        Save();
    }

    public void SetClipboardLinksEnabled(bool on)
    {
        Settings.ClipboardLinksEnabled = on;
        UpdateClipboardWatcher();
        Save();
    }

    private void UpdateClipboardWatcher()
    {
        Clipboards.ImagesEnabled = Settings.ClipboardEnabled;
        Clipboards.TextEnabled = Settings.ClipboardTextEnabled;
        Clipboards.LinksEnabled = Settings.ClipboardLinksEnabled;
        Clipboards.IsEnabled = Settings.ClipboardEnabled || Settings.ClipboardTextEnabled || Settings.ClipboardLinksEnabled;
    }

    public void SetZoomOnHover(bool on)
    {
        Settings.ZoomOnHover = on;
        Save();
        ApplyRevealSettings();
    }

    public void SetSounds(bool on)
    {
        Settings.SoundOff = !on;
        // The model carries the live switch; without this the tick only went
        // quiet after a restart, which made the menu item look broken.
        Model.SoundOn = on;
        Save();
    }

    /// <summary>One settings window at a time; opening it again focuses the one
    /// already there instead of stacking a second copy.</summary>
    public void ShowSettings(int tab = 0)
    {
        if (_settings is not null)
        {
            if (!_settings.IsActive) _settings.Activate();
            return;
        }

        _settings = new SettingsWindow(this, tab) { Owner = null };
        _settings.Closed += (_, _) => _settings = null;
        _settings.Show();
        // The tray's own popup is still closing when this runs, so the new
        // window can appear without activation; ask for it explicitly.
        _settings.Activate();
    }

    public void SetKeepOnLine(int n)
    {
        if (Settings.KeepOnLine == n) return;
        Settings.KeepOnLine = n;
        Model.KeepOnLine = Settings.KeepChoice;
        Save();
        // Reducing this explicit user limit is the one operation that is
        // allowed to discard over-capacity items. A photo-size change only
        // changes how cards are laid out and must not trash source files.
        Line?.ApplyLayoutChanges(trimOverCapacity: true);
        Tray.RebuildMenu();
    }

    public void SetLineSize(string size)
    {
        if (Settings.LineSize == size) return;
        Settings.LineSize = size;
        Save();
        SetLineSizeCore(size);
        Line?.ApplyLayoutChanges();
    }

    public void OpenInboxFolder()
    {
        Inbox.Ensure();
        OpenInExplorer(Inbox.Folder);
    }

    public void OpenInExplorer(string path)
    {
        if (!Directory.Exists(path) && !File.Exists(path)) return;
        Start(new ProcessStartInfo("explorer.exe", EscapeArg(path)) { UseShellExecute = true });
    }

    /// explorer.exe parses its own command line, so quoting rather than ArgumentList.
    private static string EscapeArg(string path) => $"\"{path}\"";

    private static void Start(ProcessStartInfo info)
    {
        try { Process.Start(info); }
        catch (Exception ex) { Log.Error("open", ex); }
    }

    public void AddExtraFolder()
    {
        var dialog = new Microsoft.Win32.OpenFolderDialog
        {
            Title = Localization.T("Add Folder…"),
            Multiselect = true,
        };
        if (dialog.ShowDialog() != true) return;

        foreach (string folder in dialog.FolderNames)
        {
            if (Settings.ExtraFolders.Count >= 3) break;
            if (!Directory.Exists(folder)) continue;
            if (!Settings.ExtraFolders.Any(f => string.Equals(f, folder, StringComparison.OrdinalIgnoreCase)))
                Settings.ExtraFolders.Add(folder);
        }
        Save();
        Watchers?.Apply();
        Tray.RebuildMenu();
    }

    public void RemoveExtraFolder(string folder)
    {
        Settings.ExtraFolders.RemoveAll(f => string.Equals(f, folder, StringComparison.OrdinalIgnoreCase));
        Save();
        Watchers?.Apply();
        Tray.RebuildMenu();
    }

    /// <summary>Open the recorder for one of the four re-bindable shortcuts. If
    /// Windows refuses the new combination the old one is kept, so the user is
    /// never left with a shortcut that does nothing.</summary>
    public void RecordShortcut(string name = Toggle)
    {
        var recorder = new Input.ShortcutRecorderWindow(
            Keys.Current(name),
            shortcut => Rebind(name, shortcut),
            () => Tray.RebuildMenu());
        recorder.Show();
    }

    public bool AutostartIsOn => Autostart.IsEnabled();
    public void SetAutostart(bool on)
    {
        Autostart.Set(on);
        Tray.RebuildMenu();
    }

    public void Quit() => System.Windows.Application.Current.Shutdown();
}
