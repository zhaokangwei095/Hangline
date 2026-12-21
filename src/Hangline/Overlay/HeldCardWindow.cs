using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Hangline.Core;
using Hangline.Shell;

namespace Hangline.Overlay;

internal sealed class HeldCardWindow : Window
{
    public HeldCardWindow(PeggedItem item)
    {
        Title = Path.GetFileName(item.Path);
        Width = 440;
        Height = 320;
        MinWidth = 240;
        MinHeight = 160;
        Topmost = true;
        ShowActivated = false;
        ShowInTaskbar = false;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        var returnButton = new Button
        {
            Content = Shell.Localization.T("Return to line"),
            HorizontalAlignment = HorizontalAlignment.Right,
            Padding = new Thickness(14, 5, 14, 5),
            Margin = new Thickness(0, 8, 0, 0),
        };
        returnButton.Click += (_, _) => Close();
        DockPanel.SetDock(returnButton, Dock.Bottom);
        var layout = new DockPanel { Margin = new Thickness(12) };
        layout.Children.Add(returnButton);
        layout.Children.Add(BuildPreview(item));
        Content = layout;
        KeyDown += (_, e) => { if (e.Key == Key.Escape) Close(); };
    }

    private static FrameworkElement BuildPreview(PeggedItem item)
    {
        if (!item.IsTextCard && !item.IsLinkCard && (LoadImage(item) ?? item.Thumb as ImageSource) is { } image)
            return new Image { Source = image, Stretch = Stretch.Uniform };

        return new TextBox
        {
            Text = item.LinkTarget ?? item.TextContent ?? Path.GetFileName(item.Path),
            IsReadOnly = true,
            Padding = new Thickness(8),
            TextWrapping = TextWrapping.Wrap,
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
        };
    }

    private static ImageSource? LoadImage(PeggedItem item)
    {
        if (item.IsRecording) return null;
        try
        {
            var image = new BitmapImage();
            image.BeginInit();
            image.CacheOption = BitmapCacheOption.OnLoad;
            image.DecodePixelWidth = 1200;
            image.UriSource = new Uri(item.Path);
            image.EndInit();
            return image;
        }
        catch (Exception ex)
        {
            Log.Write($"held preview {item.Path}: {ex.Message}");
            return null;
        }
    }
}
