namespace Hangline.Core;

/// <summary>Only an uninterrupted hover on the same card can mature into a preview.</summary>
public sealed class HoverZoomDwell
{
    private const double Delay = 0.35;
    private double _showAt;

    public Guid? Candidate { get; private set; }

    public bool Update(Guid card, double now)
    {
        if (Candidate != card)
        {
            Candidate = card;
            _showAt = now + Delay;
        }
        return now >= _showAt - 1e-9;
    }

    public void Reset() => Candidate = null;
}
