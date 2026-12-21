namespace Hangline.Line;

/// <summary>
/// Pure selection state for line cards. The model supplies the current live
/// line order when it asks for action items; this class does not know about
/// cards, files, or the UI.
/// </summary>
public sealed class SelectionRules
{
    private readonly List<Guid> _selected = [];

    /// A snapshot of the selected IDs, in selection order. Callers cannot
    /// mutate the selection through this value.
    public List<Guid> SelectedIds => [.. _selected];

    /// Toggle one ID. The model is responsible for offering only selectable
    /// live cards to this method.
    public bool Toggle(Guid id)
    {
        int at = _selected.IndexOf(id);
        if (at >= 0)
        {
            _selected.RemoveAt(at);
            return true;
        }

        _selected.Add(id);
        return true;
    }

    /// Clear the selection and report whether anything changed.
    public bool Clear()
    {
        if (_selected.Count == 0) return false;
        _selected.Clear();
        return true;
    }

    /// Remove one ID and report whether it was selected.
    public bool Remove(Guid id)
    {
        int at = _selected.IndexOf(id);
        if (at < 0) return false;
        _selected.RemoveAt(at);
        return true;
    }

    public bool Contains(Guid id) => _selected.Contains(id);

    ///
    /// Return the cards an action should use for an anchor. When the anchor is
    /// selected, every selected live ID is returned in current line order. A
    /// plain, unselected anchor acts on itself; a stale anchor acts on nothing.
    ///
    public List<Guid> ItemsFor(Guid anchor, List<Guid> liveIds)
    {
        if (!liveIds.Contains(anchor)) return [];
        if (!Contains(anchor)) return [anchor];

        var result = new List<Guid>();
        foreach (Guid id in liveIds)
        {
            if (Contains(id)) result.Add(id);
        }
        return result;
    }
}
