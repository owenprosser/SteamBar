using System.Text.RegularExpressions;
using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Tests.Steam;

public class SteamGameSourceTests
{
    private const uint AccountOne = 39734273; // 76561198000000001
    private const uint AccountTwo = 39734274; // 76561198000000002

    private sealed record FakeRegistry(string? SteamPath, uint ActiveUser = 0, int RunningAppId = 0) : ISteamRegistry;

    [Fact]
    public void ConvertsSteamId64ToAccountId()
    {
        Assert.Equal(AccountOne, SteamUsers.AccountIdFromSteamId64("76561198000000001"));
        Assert.Null(SteamUsers.AccountIdFromSteamId64("12"));
        Assert.Null(SteamUsers.AccountIdFromSteamId64("not a number"));
    }

    [Fact]
    public void PrefersRegistryActiveUserWhenTheirFolderExists()
    {
        using var steam = new TempDirectory();
        steam.Write($"userdata/{AccountOne}/config/localconfig.vdf", "");
        steam.CopyFixture("loginusers.vdf", "config/loginusers.vdf");

        Assert.Equal(AccountOne, SteamUsers.SelectAccount(steam.Path, AccountOne));
    }

    [Fact]
    public void FallsBackToMostRecentLoginUser()
    {
        using var steam = new TempDirectory();
        steam.CopyFixture("loginusers.vdf", "config/loginusers.vdf");

        Assert.Equal(AccountTwo, SteamUsers.SelectAccount(steam.Path, activeUser: 0));
        Assert.Equal(AccountTwo, SteamUsers.SelectAccount(steam.Path, activeUser: 12345)); // no userdata/12345
    }

    [Fact]
    public void WithoutMostRecentPicksLatestTimestamp()
    {
        using var steam = new TempDirectory();
        steam.Write("config/loginusers.vdf", Regex.Replace(Fixtures.Read("loginusers.vdf"), "\"MostRecent\"\\s+\"1\"", "\"MostRecent\" \"0\""));

        Assert.Equal(AccountOne, SteamUsers.SelectAccount(steam.Path, 0));
    }

    [Fact]
    public void FallsBackToTheOnlyUserdataFolder()
    {
        using var steam = new TempDirectory();
        steam.Write($"userdata/{AccountTwo}/config/localconfig.vdf", "");
        steam.Write("userdata/ac/readme.txt", "");

        Assert.Equal(AccountTwo, SteamUsers.SelectAccount(steam.Path, 0));

        steam.Write($"userdata/{AccountOne}/config/localconfig.vdf", "");
        Assert.Null(SteamUsers.SelectAccount(steam.Path, 0));
    }

    [Fact]
    public void ReadsLastPlayedFromLocalConfig()
    {
        var lastPlayed = LocalConfig.LastPlayed(Vdf.ParseFile(Fixtures.PathOf("localconfig.vdf")));

        Assert.Equal(
            new Dictionary<int, long> { [1145350] = 1763380000, [570] = 1699000000, [440] = 1650000000 },
            lastPlayed);
    }

    [Fact]
    public void BuildsGameListFromManifestsAndActiveUsersLastPlayed()
    {
        using var steam = new TempDirectory();
        using var extra = new TempDirectory();
        steam.Write("steamapps/libraryfolders.vdf", SteamLibraryTests.LibraryFoldersVdf(steam.Path, extra.Path));
        steam.CopyFixture("appmanifest_1145350.acf", "steamapps/appmanifest_1145350.acf");
        steam.CopyFixture("appmanifest_228980.acf", "steamapps/appmanifest_228980.acf");
        extra.CopyFixture("appmanifest_570.acf", "steamapps/appmanifest_570.acf");
        extra.CopyFixture("appmanifest_1086940.acf", "steamapps/appmanifest_1086940.acf");
        steam.CopyFixture("localconfig.vdf", $"userdata/{AccountTwo}/config/localconfig.vdf");
        steam.CopyFixture("loginusers.vdf", "config/loginusers.vdf");

        var games = new SteamGameSource(new FakeRegistry(steam.Path)).Games();

        Assert.Equal(
            [
                new GameInfo(1145350, "Hades II", 1763380000, true, 12884901888, false),    // localconfig newer than manifest
                new GameInfo(570, "Dota 2", 1700000000, true, 12884901888, false),          // manifest newer than localconfig
                new GameInfo(1086940, "Baldur's Gate 3", 0, false, 12884901888, true),      // still downloading
                new GameInfo(228980, "Steamworks Common Redistributables", 0, true, 12884901888, false),
            ],
            games);
    }

    [Fact]
    public void NoSteamMeansNoGamesAndNoIcons()
    {
        var source = new SteamGameSource(new FakeRegistry(SteamPath: null));

        Assert.Empty(source.Games());
        Assert.Null(source.IconPath(570));
        Assert.Empty(new SteamGameSource(new FakeRegistry("/definitely/not/here")).Games());
    }

    [Fact]
    public void IconPathUsesSteamFolderFromRegistry()
    {
        using var steam = new TempDirectory();
        var icon = steam.Write("appcache/librarycache/570_icon.jpg", "jpg");

        Assert.Equal(icon, new SteamGameSource(new FakeRegistry(steam.Path)).IconPath(570));
    }

    [Fact]
    public void CorruptLoginUsersAndLocalConfigDegradeGracefully()
    {
        using var steam = new TempDirectory();
        steam.Write("config/loginusers.vdf", "\"users\" { \"unterminated");
        steam.Write($"userdata/{AccountOne}/config/localconfig.vdf", "\"x\" { \"unterminated");

        Assert.Equal(AccountOne, SteamUsers.SelectAccount(steam.Path, 0)); // falls through to the only userdata folder
        Assert.Empty(LocalConfig.LastPlayed(steam.Path, AccountOne));
        Assert.Empty(new SteamGameSource(new FakeRegistry(steam.Path)).Games());
    }
}
