using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Hangline.Core;
using Hangline.Interop;
using Hangline.Line;

namespace Hangline.Overlay;

/// <summary>One enlarged image, in its own nonactivating, click-through window.</summary>
internal sealed class HoverZoomOverlay : IDisposable
{
    private const double Gap = 34;
    private const double ShadowMargin = 20;
    private const double MaxWidth = 560;
    private const double MaxHeight = 420;
    private const int WsPopup = unchecked((int)0x80000000);

    private readonly HwndSource _source;
    private readonly ImageVisual _visual;

    private HoverZoomOverlay(RectD frame, double monitorScale, BitmapSource thumbnail)
    {
        int left = (int)Math.Floor(frame.Left);
        int top = (int)Math.Floor(frame.Top);
        int width = (int)Math.Ceiling(frame.Right) - left;
        int height = (int)Math.Ceiling(frame.Bottom) - top;
        // The popup is born at its final position in physical pixels. WPF Window.Left/Top
        // would be in the previous monitor's DIPs on mixed-DPI desktops.
        _source = new HwndSource(new HwndSourceParameters(nameof(HoverZoomOverlay), width, height)
        {
            PositionX = left,
            PositionY = top,
            WindowStyle = WsPopup,
            ExtendedWindowStyle = (int)(NativeMethods.WS_EX_TOOLWINDOW | NativeMethods.WS_EX_NOACTIVATE |
                                        NativeMethods.WS_EX_TRANSPARENT | NativeMethods.WS_EX_TOPMOST),
            UsesPerPixelOpacity = true,
        });

        var pixels = _source.CompositionTarget!.TransformFromDevice;
        Rect card = new Rect(
            pixels.Transform(new Point(frame.X - left + ShadowMargin * monitorScale,
                                       frame.Y - top + ShadowMargin * monitorScale)),
            new Size((frame.Width - 2 * ShadowMargin * monitorScale) / monitorScale,
                     (frame.Height - 2 * ShadowMargin * monitorScale) / monitorScale));
        _visual = new ImageVisual(card, thumbnail);
        _source.RootVisual = _visual;
        NativeMethods.SetWindowPos(_source.Handle, NativeMethods.HWND_TOPMOST, 0, 0, 0, 0,
            NativeMethods.SWP_NOMOVE | NativeMethods.SWP_NOSIZE | NativeMethods.SWP_NOACTIVATE |
            NativeMethods.SWP_SHOWWINDOW);
    }

    public static HoverZoomOverlay? Show(string path, BitmapSource thumbnail, MonitorInfo monitor, double lineBottom)
    {
        SizeD image = new(thumbnail.PixelWidth, thumbnail.PixelHeight);
        if (Frame(monitor.WorkArea, monitor.Scale, lineBottom, image) is not { } frame) return null;

        var overlay = new HoverZoomOverlay(frame, monitor.Scale, thumbnail);
        int cap = (int)Math.Ceiling(Math.Max(frame.Width, frame.Height) -
                                   2 * (ShadowMargin + Layout.FrameInset) * monitor.Scale);
        _ = overlay.SharpenAsync(path, cap, image.Width >= image.Height);
        return overlay;
    }

    // Center on the monitor, not on each card; lower the preview only if the line needs room.
    internal static RectD? Frame(RectD workArea, double scale, double lineBottom, SizeD image)
    {
        if (image.IsEmpty || scale <= 0) return null;
        double margin = ShadowMargin * scale;
        double inset = Layout.FrameInset * scale;
        double firstRow = Math.Max(workArea.Top, lineBottom + Gap * scale);
        double maxWidth = Math.Min(MaxWidth * scale, workArea.Width - 2 * margin);
        double maxHeight = Math.Min(MaxHeight * scale, workArea.Bottom - firstRow - 2 * margin);
        if (maxWidth < 120 * scale || maxHeight < 120 * scale) return null;

        double fit = Math.Min((maxWidth - 2 * inset) / image.Width, (maxHeight - 2 * inset) / image.Height);
        double width = image.Width * fit + 2 * (inset + margin);
        double height = image.Height * fit + 2 * (inset + margin);
        double top = Math.Max(firstRow, workArea.CenterY - height / 2);
        return new RectD(workArea.CenterX - width / 2, top, width, height);
    }

    // The thumbnail shows immediately. A slow decoder must not block input or revive
    // the preview after its source window has been disposed.
    private async Task SharpenAsync(string path, int cap, bool landscape)
    {
        try
        {
            BitmapSource image = await Task.Run(() => LoadImage(path, cap, landscape));
            if (!_source.IsDisposed) _visual.SetImage(image);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or
                                   NotSupportedException or ArgumentException or InvalidOperationException or COMException)
        {
            // If the file moved or could not be decoded again, keep the card thumbnail.
        }
    }

    private static BitmapSource LoadImage(string path, int cap, bool landscape)
    {
        using var stream = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.ReadWrite | FileShare.Delete);
        var image = new BitmapImage();
        image.BeginInit();
        image.StreamSource = stream;
        image.CacheOption = BitmapCacheOption.OnLoad;
        image.CreateOptions = BitmapCreateOptions.IgnoreColorProfile;
        if (landscape) image.DecodePixelWidth = cap;
        else image.DecodePixelHeight = cap;
        image.EndInit();
        image.Freeze();
        return image;
    }

    public void Dispose() => _source.Dispose();

    private sealed class ImageVisual : FrameworkElement
    {
        private readonly Rect _card;
        private BitmapSource _image;

        public ImageVisual(Rect card, BitmapSource image)
        {
            _card = card;
            _image = image;
            IsHitTestVisible = false;
            Focusable = false;
            RenderOptions.SetBitmapScalingMode(this, BitmapScalingMode.HighQuality);
        }

        public void SetImage(BitmapSource image)
        {
            _image = image;
            InvalidateVisual();
        }

        protected override void OnRender(DrawingContext dc)
        {
            GlassFrame.DrawShadow(dc, _card, hovered: true);
            GlassFrame.Draw(dc, _card, Layout.FrameRadius);
            Rect photo = GlassFrame.PhotoRect(_card);
            GlassFrame.PushPhotoClip(dc, photo);
            dc.DrawImage(_image, photo);
            dc.Pop();
            Badges.StrokePhoto(dc, photo);
        }
    }
}
