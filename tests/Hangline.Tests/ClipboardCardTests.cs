using Hangline.Core;

namespace Hangline.Tests;

public sealed class ClipboardCardTests
{
    [Theory]
    [InlineData(" https://example.com/guide?q=a ", true)]
    [InlineData("http://example.com", true)]
    [InlineData("https://example.com\nextra", false)]
    [InlineData("https://example.com/a b", false)]
    [InlineData("https://user:secret@example.com", false)]
    [InlineData("file:///C:/Windows", false)]
    [InlineData("mailto:hello@example.com", false)]
    public void Only_a_single_http_or_https_address_opens_as_a_link(string text, bool isLink)
    {
        Assert.Equal(isLink, ClipboardCard.LinkAddress(text) is not null);
    }

    [Theory]
    [InlineData("some copied text", false, true, false)]
    [InlineData("https://example.com", true, false, false)]
    [InlineData("https://example.com", false, true, true)]
    [InlineData("  \n\t", true, true, false)]
    [InlineData("note\nsecond line", true, false, true)]
    public void Text_and_link_capture_are_independent_opt_ins(string text, bool notes, bool links, bool accepted)
    {
        Assert.Equal(accepted, ClipboardCard.Accepts(text, notes, links));
    }

    [Fact]
    public void Oversize_clipboard_text_is_not_saved()
    {
        Assert.False(ClipboardCard.Accepts(new string('x', 100_001), true, true));
    }

    [Theory]
    [InlineData(false, true, true, true, "None")]
    [InlineData(true, true, true, true, "Files")]
    [InlineData(true, false, true, true, "Image")]
    [InlineData(true, false, false, true, "Text")]
    [InlineData(true, false, false, false, "None")]
    public void Private_and_richer_clipboard_formats_take_precedence_over_text(
        bool allowed, bool files, bool image, bool text, string expected)
    {
        Assert.Equal(expected, ClipboardCard.Source(allowed, files, image, text).ToString());
    }
}
