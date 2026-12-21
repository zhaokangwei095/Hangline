using Hangline.Core;
using Hangline.Shell;

namespace Hangline.Line;

/// <summary>
/// The line itself: what hangs on it and what may be done to each item. The
/// files never move — the line is only a view onto them. Anything that touches
/// the disk or the shell arrives through an injected delegate, so the rules can
/// be tested without a screen.
/// </summary>
public sealed class LineModel
{
    private const int MaxUndoSteps = 20;
    private readonly record struct TakenDown(string Path, double Order, bool IsPinned);

    private readonly List<PeggedItem> _items = [];
    private readonly SelectionRules _selection = new();
    private readonly List<List<TakenDown>> _undo = [];
    private List<PeggedItem>? _onLine;
    private double _nextOrder;

    // Held cards stay in the model's order, but not in the painted or hit-tested line.
    public IReadOnlyList<PeggedItem> Items => _onLine ??= _items.Where(i => !i.IsHeld).ToList();

    public IReadOnlyList<PeggedItem> HeldItems => _items.Where(i => i.IsHeld).ToList();

    public bool CanRestoreTakenDown => _undo.Count > 0;

    public bool IsSelected(Guid id) => _selection.Contains(id);

    public void ToggleSelection(Guid id)
    {
        PeggedItem? item = Find(id);
        if (item is null || item.IsFalling || item.IsFlying) return;
        _selection.Toggle(id);
        Changed?.Invoke();
    }

    public void ClearSelection()
    {
        if (_selection.Clear()) Changed?.Invoke();
    }

    public IReadOnlyList<PeggedItem> ItemsFor(Guid anchor)
    {
        var liveIds = Items.Where(i => !i.IsFalling && !i.IsFlying)
            .Select(i => i.Id).ToList();
        var ids = _selection.ItemsFor(anchor, liveIds).ToHashSet();
        return Items.Where(i => ids.Contains(i.Id)).ToList();
    }

    public LineSize Size { get; set; } = LineSize.Medium;
    public int? KeepOnLine { get; set; }

    /// How many photos fit across the screen.
    public int Visible { get; set; } = Layout.DefaultMaxItems;

    /// What the line holds, which may be more than fits when Keep on line is set.
    /// Derived so it can never disagree with the screen it was placed on.
    public int MaxItems => Math.Max(Visible, KeepOnLine ?? Visible);

    /// How far the line is scrolled towards older photos; 0 shows the newest.
    public double Scroll { get; set; }

    /// More photos than fit across the screen, so there is somewhere to scroll
    /// to and the gaps between cards take the pointer as well.
    public bool Overflows => LineRules.ScrollBandTakesPointer(Items.Count, Visible, KeepOnLine);

    public bool Revealed { get; set; }
    public bool SoundOn { get; set; } = true;
    public bool QuietHang { get; set; }

    public Guid? CopiedId { get; set; }
    public Guid? DraggingId { get; set; }
    public Guid? PressedId { get; set; }

    /// Structure changed: cards were added, removed or moved.
    public event Action? Changed;

    /// A card is about to fall; the overlay draws it across the whole screen.
    public event Action<PeggedItem>? Falling;

    /// A preview opens when IsHeld is true, and closes when it becomes false.
    public event Action<PeggedItem>? HeldChanged;

    public Action<string, double>? PlaySound { get; set; }

    /// Run something some seconds later, on the UI thread.
    public Action<double, Action>? Delay { get; set; }

    public Func<string, bool> Exists { get; set; } = System.IO.File.Exists;
    public Func<string, bool> InInbox { get; set; } = _ => false;

    /// Returns false if the file could not be moved to the Recycle Bin.
    public Func<string, bool> Recycle { get; set; } = _ => false;

    public int LiveCount => LineRules.LiveCount(Items);

    public PeggedItem? Find(Guid id) => _items.FirstOrDefault(i => i.Id == id && !i.IsHeld);

    public PeggedItem? FindByPath(string path) => _items.FirstOrDefault(i => FileKind.SamePath(i.Path, path));

    public bool SetPinned(Guid id, bool pinned)
    {
        if (Find(id) is not { IsFalling: false, IsFlying: false } item || item.IsPinned == pinned)
            return false;
        item.IsPinned = pinned;
        Changed?.Invoke();
        return true;
    }

    public bool Hold(Guid id)
    {
        if (Find(id) is not { IsFalling: false, IsFlying: false } item) return false;
        item.IsHeld = true;
        _selection.Remove(id);
        RelayoutAfterHold(item);
        return true;
    }

    public bool ReleaseHold(Guid id)
    {
        PeggedItem? item = _items.Find(i => i.Id == id && i.IsHeld);
        if (item is null) return false;
        bool exists = Exists(item.Path);
        EndHold(item, exists);
        return exists;
    }

    private void EndHold(PeggedItem item, bool keepOnLine)
    {
        item.IsHeld = false;
        if (!keepOnLine) _items.Remove(item);
        RelayoutAfterHold(item);
    }

    private void RelayoutAfterHold(PeggedItem item)
    {
        _onLine = null;
        Scroll = LineRules.ClampScroll(Scroll, Items.Count, Visible, Layout.Spacing(Size));
        Changed?.Invoke();
        HeldChanged?.Invoke(item);
    }

    public bool IsInInbox(Guid id)
    {
        PeggedItem? item = Find(id);
        return item is not null && InInbox(item.Path);
    }

    /// <summary>Put a file on the line. Returns null if it was already there or
    /// its pixels could not be decoded.</summary>
    /// <param name="captured">Where it was captured on screen. A capture that
    /// knows its origin flies in from there; anything else simply appears.</param>
    public PeggedItem? Hang(string path, bool flying = false, bool quietly = false, RectD? captured = null)
    {
        if (LineRules.AlreadyHung(_items, path)) return null;

        var item = new PeggedItem
        {
            Path = path,
            LineOrder = _nextOrder++,
            IsFlying = flying && captured is not null,
            CaptureRect = captured,
        };
        if (!Read(item)) return null;

        _items.Add(item);
        _onLine = null;
        Scroll = 0;

        // Let at most one old card go. If all the old cards are pinned or held,
        // keep the new arrival rather than immediately evicting it.
        foreach (PeggedItem oldest in CardLifecycleRules.CapacityEvictions(_items, MaxItems, 1, item.Id))
            LetGo(oldest.Id);

        if (!quietly) PlaySound?.Invoke("Tink", 0.35);
        Changed?.Invoke();
        return item;
    }

    /// Add a clipboard note or link. The file is already written to the private
    /// clipboard folder, so this only attaches a card to it.
    public PeggedItem? HangContent(string path, bool quietly = false) => Hang(path, quietly: quietly);

    /// The capture has reached the line: the real card takes over.
    public void Land(Guid id)
    {
        if (Find(id) is { } item) item.IsFlying = false;
        Changed?.Invoke();
    }

    /// Take a card off the line, leaving its file alone. Not undoable by itself.
    public void Drop(Guid id, bool quietly = false)
    {
        if (Find(id) is not { IsFalling: false } item) return;

        Falling?.Invoke(item);
        item.IsFalling = true;
        _selection.Remove(id);
        Changed?.Invoke();
        if (!quietly) PlaySound?.Invoke("Pop", 0.25);

        // Only this instance may be cleaned up; undo can restore the same path
        // before the animation finishes, with a new card ID.
        After(0.6, () =>
        {
            if (!_items.Remove(item)) return;
            _onLine = null;
            Changed?.Invoke();
        });
    }

    /// Automatic capacity eviction retains the existing Inbox recycling policy.
    public void LetGo(Guid id) => RemoveLoose(id, quietly: true);

    private void RemoveLoose(Guid id, bool quietly)
    {
        if (Find(id) is not { } item || !CardLifecycleRules.IsLoose(item)) return;
        bool recycled = InInbox(item.Path) && Recycle(item.Path);
        if (recycled && SoundOn && !quietly) PlaySound?.Invoke("Trash", 1);
        Drop(id, quietly || recycled);
    }

    /// A manual discard only removes the card, never its underlying file.
    public void Discard(Guid id, bool quietly = false) => TakeDownManual([id], quietly);

    /// Take a selection down as a single undo step.
    public void TakeDown(IReadOnlyList<PeggedItem> live) => TakeDownManual(live.Select(i => i.Id), quietly: false);

    private void TakeDownManual(IEnumerable<Guid> ids, bool quietly)
    {
        var requested = ids.ToHashSet();
        var cards = Items.Where(i => !i.IsFalling && requested.Contains(i.Id)).ToList();
        if (cards.Count == 0) return;

        _undo.Add(cards.Select(i => new TakenDown(i.Path, i.LineOrder, i.IsPinned)).ToList());
        if (_undo.Count > MaxUndoSteps) _undo.RemoveAt(0);
        // Remove the whole selection now, so undo never races a delayed discard.
        for (int n = 0; n < cards.Count; n++) Drop(cards[n].Id, quietly || n > 0);
    }

    /// Restore the last manual action without moving, deleting, or evicting files.
    public int RestoreTakenDown()
    {
        if (!CanRestoreTakenDown) return 0;
        List<TakenDown> step = _undo[^1];
        _undo.RemoveAt(_undo.Count - 1);

        int restored = 0;
        foreach (TakenDown saved in step)
        {
            if (!Exists(saved.Path) || LineRules.AlreadyHung(_items, saved.Path)) continue;
            var item = new PeggedItem { Path = saved.Path, LineOrder = saved.Order, IsPinned = saved.IsPinned };
            if (!Read(item)) continue;

            // Replace the old slot if its fall is still running.
            int index = _items.FindIndex(other => other.LineOrder >= saved.Order);
            if (index < 0) _items.Add(item);
            else if (_items[index].LineOrder == saved.Order) _items[index] = item;
            else _items.Insert(index, item);
            restored++;
        }
        _onLine = null;
        Changed?.Invoke();
        return restored;
    }

    public void TakeEverythingDown() => TakeDownLoose(Items);

    public void TakeDownNeighbours(Guid id, bool toTheLeft) =>
        TakeDownLoose(LineRules.Neighbours(Items, id, toTheLeft));

    private void TakeDownLoose(IReadOnlyList<PeggedItem> source)
    {
        var loose = source.Where(CardLifecycleRules.IsLoose).ToList();
        for (int n = 0; n < loose.Count; n++)
        {
            Guid id = loose[n].Id;
            bool quiet = n > 0;
            After(0.06 * n, () => RemoveLoose(id, quietly: quiet));
        }
    }

    private void After(double seconds, Action action)
    {
        if (Delay is { } delay) delay(seconds, action);
        else action();
    }

    /// Photos whose file was deleted or moved away fall off by themselves.
    public void Prune()
    {
        foreach (PeggedItem item in LineRules.MissingFiles(_items, Exists))
        {
            if (item.IsHeld) EndHold(item, keepOnLine: false);
            else Drop(item.Id, quietly: true);
        }
    }

    /// After Keep on line is lowered, the oldest photos past it go the way of a
    /// full line.
    public void TrimOverCapacity()
    {
        foreach (PeggedItem item in CardLifecycleRules.CapacityEvictions(_items, MaxItems, int.MaxValue)) LetGo(item.Id);
        Scroll = 0;
        Changed?.Invoke();
    }

    public void ScrollBy(double delta)
    {
        double next = LineRules.ClampScroll(Scroll + delta, Items.Count, Visible, Layout.Spacing(Size));
        if (Math.Abs(next - Scroll) < 0.01) return;
        Scroll = next;
        Changed?.Invoke();
    }

    /// Everything comes back as it was. This runs before the line knows its
    /// screen, so capacity must not be applied: photos would fall off a wide
    /// screen's line at every launch.
    public void Restore(IEnumerable<string> paths, IEnumerable<string>? pinnedPaths = null)
    {
        var pins = (pinnedPaths ?? []).Select(FileKind.Normalize).ToHashSet(StringComparer.OrdinalIgnoreCase);
        foreach (string path in LineRules.RestorablePaths(paths.ToList(), Exists))
        {
            if (LineRules.AlreadyHung(_items, path)) continue;
            var item = new PeggedItem { Path = path, LineOrder = _nextOrder++, IsPinned = pins.Contains(FileKind.Normalize(path)) };
            if (Read(item)) _items.Add(item);
        }
        _onLine = null;
        Changed?.Invoke();
    }

    // The preview is session-local; held cards come back on the line next time.
    public IReadOnlyList<string> PathsToSave() => LineRules.PathsToSave(_items);

    public IReadOnlyList<string> PinnedPathsToSave() =>
        _items.Where(i => i.IsPinned && !i.IsFalling).Select(i => i.Path).ToList();

    /// After a change of size, every photo is redrawn sharp at the new one.
    public void ReloadThumbnails()
    {
        foreach (PeggedItem item in _items)
        {
            if (item.IsFalling) continue;
            Read(item);
        }
        Changed?.Invoke();
    }

    /// After editing, the photo on the line shows the new version, in place:
    /// the card keeps its id and does not re-hang.
    public bool ReloadThumbnailFor(string path)
    {
        PeggedItem? item = _items.FirstOrDefault(i => FileKind.SamePath(i.Path, path) && !i.IsFalling);
        if (item is null) return false;
        if (!Read(item)) return false;
        Changed?.Invoke();
        return true;
    }

    public void ClearCopiedFlag()
    {
        Guid? id = CopiedId;
        if (id is null) return;
        Delay?.Invoke(1.2, () =>
        {
            if (CopiedId == id) { CopiedId = null; Changed?.Invoke(); }
        });
    }

    public IReadOnlyList<PeggedItem> Live() => Items.Where(i => !i.IsFalling).ToList();

    public bool NeighboursLeft(Guid id) => LineRules.Neighbours(Items, id, toTheLeft: true).Any(CardLifecycleRules.IsLoose);

    public bool NeighboursRight(Guid id) => LineRules.Neighbours(Items, id, toTheLeft: false).Any(CardLifecycleRules.IsLoose);

    /// Decode a card's image and take its size from the same object, so layout
    /// and pixels cannot disagree.
    private bool Read(PeggedItem item)
    {
        if (item.IsTextCard)
        {
            try
            {
                item.TextContent = File.ReadAllText(item.Path);
                item.NaturalSize = new SizeD(140, 100);
                item.Thumb = null;
                return true;
            }
            catch (Exception ex)
            {
                Log.Write($"note failed {Path.GetFileName(item.Path)}: {ex.Message}");
                return false;
            }
        }
        if (item.IsLinkCard)
        {
            try
            {
                item.LinkTarget = File.ReadLines(item.Path).FirstOrDefault(line => line.StartsWith("URL=", StringComparison.OrdinalIgnoreCase))?[4..];
                if (string.IsNullOrWhiteSpace(item.LinkTarget)) return false;
                item.TextContent = item.LinkTarget;
                item.NaturalSize = new SizeD(140, 100);
                item.Thumb = null;
                return true;
            }
            catch (Exception ex)
            {
                Log.Write($"link failed {Path.GetFileName(item.Path)}: {ex.Message}");
                return false;
            }
        }

        ThumbLoader.Decoded? decoded = ThumbLoader.Load(item.Path, Size);
        if (decoded is null) return false;
        item.Thumb = decoded.Value.Image;
        item.NaturalSize = decoded.Value.Size;
        item.TextContent = null;
        item.LinkTarget = null;
        return true;
    }
}
