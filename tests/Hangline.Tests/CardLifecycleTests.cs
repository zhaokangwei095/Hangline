using System.IO;
using Hangline.Core;
using Hangline.Line;

namespace Hangline.Tests;

public sealed class CardLifecycleTests : IDisposable
{
    private readonly string _folder = Path.Combine(Path.GetTempPath(), "HanglineCardTests-" + Guid.NewGuid());

    [Fact]
    public void Capacity_uses_the_oldest_unpinned_card_without_counting_held_or_falling_cards()
    {
        var model = new LineModel();
        PeggedItem pinned = Add(model, "pinned");
        PeggedItem held = Add(model, "held");
        model.SetPinned(pinned.Id, true);
        model.Hold(held.Id);
        var falling = new PeggedItem { Path = "falling", IsFalling = true };
        var oldest = new PeggedItem { Path = "oldest" };
        var newest = new PeggedItem { Path = "newest" };
        List<PeggedItem> cards = [pinned, held, falling, oldest, newest];

        Assert.Empty(CardLifecycleRules.CapacityEvictions(cards, 3, 3));
        Assert.Equal(new[] { oldest }, CardLifecycleRules.CapacityEvictions(cards, 2, 3));
        Assert.Equal(new[] { oldest, newest }, CardLifecycleRules.CapacityEvictions(cards, 0, 3));
    }

    [Fact]
    public void New_arrivals_and_later_trimming_do_not_evict_pinned_cards()
    {
        var model = new LineModel { Visible = 1 };
        PeggedItem pinned = Add(model, "pinned");
        Assert.True(model.SetPinned(pinned.Id, true));
        PeggedItem next = Add(model, "next");
        Assert.Equal(new[] { pinned, next }, model.Live());

        PeggedItem newest = Add(model, "newest");
        Assert.Equal(new[] { pinned, newest }, model.Live());
        model.TrimOverCapacity();
        Assert.Equal(new[] { pinned }, model.Live());
        Assert.False(model.CanRestoreTakenDown);
    }

    [Fact]
    public void Pin_state_round_trips_by_path_without_evicting_at_startup()
    {
        var first = new LineModel();
        PeggedItem item = Add(first, "pinned");
        PeggedItem loose = Add(first, "loose");
        first.SetPinned(item.Id, true);

        var restored = new LineModel { Visible = 1 };
        restored.Restore(first.PathsToSave(), first.PinnedPathsToSave().Select(p => p.ToUpperInvariant()));
        Assert.Equal(new[] { item.Path, loose.Path }, restored.PathsToSave());
        Assert.Equal(new[] { item.Path }, restored.PinnedPathsToSave());
    }

    [Fact]
    public void Held_cards_leave_the_line_and_return_in_order_without_duplicate_cards()
    {
        var model = new LineModel();
        var holdChanges = new List<(Guid, bool)>();
        model.HeldChanged += item => holdChanges.Add((item.Id, item.IsHeld));
        PeggedItem first = Add(model, "first");
        PeggedItem second = Add(model, "second");
        PeggedItem third = Add(model, "third");
        model.ToggleSelection(first.Id);
        model.SetPinned(first.Id, true);

        Assert.True(model.Hold(first.Id));
        Assert.False(model.Hold(first.Id));
        Assert.True(model.Hold(second.Id));
        Assert.Equal(new[] { third }, model.Items);
        Assert.Equal(new[] { first, second }, model.HeldItems);
        Assert.Equal(1, model.LiveCount);
        Assert.False(model.IsSelected(first.Id));
        Assert.Null(model.Find(first.Id));
        Assert.Null(model.HangContent(first.Path));
        Assert.Equal(new[] { first.Path, second.Path, third.Path }, model.PathsToSave());

        Assert.True(model.ReleaseHold(first.Id));
        Assert.True(model.ReleaseHold(second.Id));
        Assert.Equal(new[] { first, second, third }, model.Live());
        Assert.True(first.IsPinned);
        Assert.Equal(new[] { (first.Id, true), (second.Id, true), (first.Id, false), (second.Id, false) }, holdChanges);
    }

    [Fact]
    public void A_missing_held_card_closes_its_preview_without_becoming_undoable()
    {
        var model = new LineModel();
        PeggedItem item = Add(model, "held");
        model.Hold(item.Id);
        var released = new List<Guid>();
        model.HeldChanged += changed => { if (!changed.IsHeld) released.Add(changed.Id); };

        File.Delete(item.Path);
        model.Prune();

        Assert.Empty(model.HeldItems);
        Assert.Empty(model.PathsToSave());
        Assert.Equal(new[] { item.Id }, released);
        Assert.False(model.CanRestoreTakenDown);
    }

    [Fact]
    public void Manual_selection_restores_original_order_and_pins_as_one_non_destructive_step()
    {
        var model = new LineModel { InInbox = _ => true, Recycle = _ => throw new InvalidOperationException("Must not recycle") };
        PeggedItem first = Add(model, "first");
        PeggedItem middle = Add(model, "middle");
        PeggedItem last = Add(model, "last");
        model.SetPinned(last.Id, true);
        model.TakeDown([last, first, first]);

        Assert.Equal(new[] { middle }, model.Live());
        Assert.True(File.Exists(first.Path));
        Assert.True(File.Exists(last.Path));
        Assert.True(model.CanRestoreTakenDown);
        Assert.Equal(2, model.RestoreTakenDown());
        Assert.Equal(new[] { first.Path, middle.Path, last.Path }, model.PathsToSave());
        Assert.Equal(new[] { last.Path }, model.PinnedPathsToSave());
        Assert.False(model.CanRestoreTakenDown);
    }

    [Fact]
    public void A_pending_fall_cannot_remove_the_card_restored_by_undo()
    {
        var work = new List<Action>();
        var model = new LineModel { Delay = (_, action) => work.Add(action) };
        PeggedItem item = Add(model, "before");
        model.Discard(item.Id);
        Assert.Equal(1, model.RestoreTakenDown());

        foreach (Action finish in work) finish();

        Assert.Equal(new[] { item.Path }, model.PathsToSave());
    }

    [Fact]
    public void Undo_skips_missing_files_and_does_not_duplicate_files_already_rehung()
    {
        var model = new LineModel();
        PeggedItem missing = Add(model, "missing");
        PeggedItem existing = Add(model, "existing");
        PeggedItem restorable = Add(model, "restorable");
        model.TakeDown([missing, existing, restorable]);
        File.Delete(missing.Path);
        Add(model, "existing");

        Assert.Equal(1, model.RestoreTakenDown());
        Assert.Equal(new[] { restorable.Path, existing.Path }, model.PathsToSave());
        Assert.False(model.CanRestoreTakenDown);
    }

    [Fact]
    public void Undo_at_capacity_does_not_evict_or_recycle_another_card()
    {
        var model = new LineModel { Visible = 1, InInbox = _ => true, Recycle = _ => throw new InvalidOperationException("Must not recycle") };
        PeggedItem taken = Add(model, "taken");
        model.Discard(taken.Id);
        PeggedItem arrived = Add(model, "arrived");

        Assert.Equal(1, model.RestoreTakenDown());
        Assert.Equal(new[] { taken.Path, arrived.Path }, model.PathsToSave());
    }

    [Fact]
    public void Neighbour_and_global_take_down_leave_pinned_cards_and_do_not_create_history()
    {
        var model = new LineModel();
        PeggedItem pinned = Add(model, "pinned");
        PeggedItem left = Add(model, "left");
        PeggedItem anchor = Add(model, "anchor");
        model.SetPinned(pinned.Id, true);

        model.TakeDownNeighbours(anchor.Id, toTheLeft: true);
        Assert.Null(model.Find(left.Id));
        Assert.False(model.NeighboursLeft(anchor.Id));
        model.TakeEverythingDown();

        Assert.Equal(new[] { pinned }, model.Live());
        Assert.False(model.CanRestoreTakenDown);
    }

    private PeggedItem Add(LineModel model, string name)
    {
        Directory.CreateDirectory(_folder);
        string path = Path.Combine(_folder, name + ".txt");
        File.WriteAllText(path, name);
        return Assert.IsType<PeggedItem>(model.HangContent(path));
    }

    public void Dispose()
    {
        if (Directory.Exists(_folder)) Directory.Delete(_folder, recursive: true);
    }
}
