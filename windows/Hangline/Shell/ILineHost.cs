namespace Hangline.Shell;

/// <summary>
/// What the tray and the gestures need from the line, so this layer can be
/// built and tested before the rope exists.
/// </summary>
public interface ILineHost
{
    bool Revealed { get; }
    int LiveCount { get; }
    void Toggle();
    void TakeEverythingDown();

    /// Called after a menu change that moves or redraws cards. Trimming is
    /// reserved for an explicit reduction of the keep-on-line limit; resizing
    /// photos must not delete files merely because fewer fit on screen.
    void ApplyLayoutChanges(bool trimOverCapacity = false);
}
