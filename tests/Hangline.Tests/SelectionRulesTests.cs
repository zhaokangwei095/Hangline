using Hangline.Line;

namespace Hangline.Tests;

public sealed class SelectionRulesTests
{
    [Fact]
    public void Toggling_an_id_selects_then_deselects_it()
    {
        var rules = new SelectionRules();
        Guid id = Guid.NewGuid();

        Assert.True(rules.Toggle(id));
        Assert.True(rules.Contains(id));

        Assert.True(rules.Toggle(id));
        Assert.False(rules.Contains(id));
        Assert.Empty(rules.SelectedIds);
    }

    [Fact]
    public void A_selected_anchor_returns_selected_live_ids_in_line_order()
    {
        var rules = new SelectionRules();
        Guid oldest = Guid.NewGuid();
        Guid anchor = Guid.NewGuid();
        Guid newest = Guid.NewGuid();
        Guid falling = Guid.NewGuid();
        rules.Toggle(newest);
        rules.Toggle(anchor);
        rules.Toggle(oldest);
        rules.Toggle(falling);

        Assert.Equal(
            new[] { oldest, anchor, newest },
            rules.ItemsFor(anchor, [oldest, anchor, newest]));
    }

    [Fact]
    public void An_unselected_live_anchor_acts_on_itself_only()
    {
        var rules = new SelectionRules();
        Guid selected = Guid.NewGuid();
        Guid anchor = Guid.NewGuid();
        rules.Toggle(selected);

        Assert.Equal(new[] { anchor }, rules.ItemsFor(anchor, [selected, anchor]));
    }

    [Fact]
    public void A_stale_anchor_has_no_action_items()
    {
        var rules = new SelectionRules();
        Guid selected = Guid.NewGuid();
        Guid stale = Guid.NewGuid();
        rules.Toggle(selected);

        Assert.Empty(rules.ItemsFor(stale, [selected]));
    }

    [Fact]
    public void Clearing_and_removing_are_idempotent_and_report_changes()
    {
        var rules = new SelectionRules();
        Guid first = Guid.NewGuid();
        Guid second = Guid.NewGuid();
        rules.Toggle(first);
        rules.Toggle(second);

        Assert.True(rules.Remove(first));
        Assert.False(rules.Remove(first));
        Assert.True(rules.Contains(second));

        Assert.True(rules.Clear());
        Assert.False(rules.Clear());
        Assert.Empty(rules.SelectedIds);
    }

    [Fact]
    public void The_selected_ids_snapshot_does_not_mutate_selection()
    {
        var rules = new SelectionRules();
        Guid id = Guid.NewGuid();
        rules.Toggle(id);

        List<Guid> snapshot = rules.SelectedIds;
        snapshot.Clear();

        Assert.True(rules.Contains(id));
    }
}
