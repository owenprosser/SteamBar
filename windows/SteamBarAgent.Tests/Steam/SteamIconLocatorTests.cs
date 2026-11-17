using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Tests.Steam;

public class SteamIconLocatorTests
{
    private const string Hash = "0123456789abcdef0123456789abcdef01234567";

    [Fact]
    public void FindsOldFlatLayoutIcon()
    {
        using var steam = new TempDirectory();
        var icon = steam.Write("appcache/librarycache/570_icon.jpg", "jpg");
        steam.Write("appcache/librarycache/570_header.jpg", "jpg");

        Assert.Equal(icon, SteamIconLocator.Find(steam.Path, 570));
    }

    [Fact]
    public void FindsHashNamedIconInPerAppFolder()
    {
        using var steam = new TempDirectory();
        steam.Write("appcache/librarycache/1145350/header.jpg", "jpg");
        steam.Write("appcache/librarycache/1145350/library_600x900.jpg", "jpg");
        steam.Write("appcache/librarycache/1145350/logo.png", "png");
        steam.Write($"appcache/librarycache/1145350/{Hash}/library_capsule.jpg", "jpg");
        var icon = steam.Write($"appcache/librarycache/1145350/{Hash}.jpg", "jpg");

        Assert.Equal(icon, SteamIconLocator.Find(steam.Path, 1145350));
    }

    [Fact]
    public void FlatLayoutWinsWhenBothExist()
    {
        using var steam = new TempDirectory();
        var flat = steam.Write("appcache/librarycache/570_icon.jpg", "jpg");
        steam.Write($"appcache/librarycache/570/{Hash}.jpg", "jpg");

        Assert.Equal(flat, SteamIconLocator.Find(steam.Path, 570));
    }

    [Fact]
    public void ReturnsNullWhenOnlyArtworkOrNothingExists()
    {
        using var steam = new TempDirectory();
        steam.Write("appcache/librarycache/440/header.jpg", "jpg");

        Assert.Null(SteamIconLocator.Find(steam.Path, 440));
        Assert.Null(SteamIconLocator.Find(steam.Path, 10));
        Assert.Null(SteamIconLocator.Find(steam.Combine("no-steam-here"), 10));
    }

    [Theory]
    [InlineData("a/b.jpg", "image/jpeg")]
    [InlineData("a/b.PNG", "image/png")]
    [InlineData("a/b.ico", "image/x-icon")]
    public void ContentTypeFollowsExtension(string path, string expected)
    {
        Assert.Equal(expected, SteamIconLocator.ContentType(path));
    }
}
