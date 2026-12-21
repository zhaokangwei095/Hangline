namespace Hangline.Core;

/// <summary>Capacity can remove only loose cards; holding a card frees its place.</summary>
public static class CardLifecycleRules
{
    public static bool IsLoose(PeggedItem card) => !card.IsPinned && !card.IsHeld && !card.IsFalling;

    public static List<PeggedItem> CapacityEvictions(
        IReadOnlyList<PeggedItem> cards, int maxItems, int limit, Guid? preserve = null)
    {
        int excess = -maxItems;
        foreach (PeggedItem card in cards)
        {
            if (!card.IsHeld && !card.IsFalling) excess++;
        }

        var evictions = new List<PeggedItem>();
        foreach (PeggedItem card in cards)
        {
            if (excess <= 0 || evictions.Count >= limit) break;
            if (!IsLoose(card) || card.Id == preserve) continue;
            evictions.Add(card);
            excess--;
        }
        return evictions;
    }
}
