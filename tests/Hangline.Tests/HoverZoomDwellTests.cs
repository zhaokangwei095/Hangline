using Hangline.Core;

namespace Hangline.Tests;

public sealed class HoverZoomDwellTests
{
    [Fact]
    public void An_image_must_remain_under_the_pointer_for_350_milliseconds()
    {
        var dwell = new HoverZoomDwell();
        Guid image = Guid.NewGuid();

        Assert.False(dwell.Update(image, 4));
        Assert.False(dwell.Update(image, 4.349));
        Assert.True(dwell.Update(image, 4.350));
        Assert.True(dwell.Update(image, 4.8));
    }

    [Fact]
    public void Moving_to_another_image_starts_a_new_delay()
    {
        var dwell = new HoverZoomDwell();
        Guid first = Guid.NewGuid();
        Guid second = Guid.NewGuid();
        dwell.Update(first, 0);

        Assert.False(dwell.Update(second, 0.34));
        Assert.False(dwell.Update(second, 0.689));
        Assert.True(dwell.Update(second, 0.69));
    }

    [Fact]
    public void Leaving_or_interacting_cancels_the_dwell_and_requires_a_fresh_hover()
    {
        var dwell = new HoverZoomDwell();
        Guid image = Guid.NewGuid();
        dwell.Update(image, 0);
        Assert.False(dwell.Update(image, 0.2));

        dwell.Reset();

        Assert.Null(dwell.Candidate);
        Assert.False(dwell.Update(image, 1));
        Assert.False(dwell.Update(image, 1.349));
        Assert.True(dwell.Update(image, 1.35));

        dwell.Reset();
        dwell.Reset();
        Assert.False(dwell.Update(image, 9));
        Assert.False(dwell.Update(image, 9.349));
        Assert.True(dwell.Update(image, 9.35));
    }
}
