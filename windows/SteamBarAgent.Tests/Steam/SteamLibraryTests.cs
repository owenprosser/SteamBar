using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Tests.Steam;

public class SteamLibraryTests
{
    [Fact]
    public void ParsesCurrentLibraryFoldersLayout()
    {
        var root = Vdf.ParseFile(Fixtures.PathOf("libraryfolders.vdf"));

        Assert.Equal(
            [@"C:\Program Files (x86)\Steam", @"D:\SteamLibrary"],
            SteamLibrary.ParseLibraryFolders(root));
    }

    [Fact]
    public void ParsesLegacyLibraryFoldersLayout()
    {
        var root = Vdf.ParseFile(Fixtures.PathOf("libraryfolders_legacy.vdf"));

        Assert.Equal(
            [@"D:\SteamLibrary", @"E:\Games\Steam"],
            SteamLibrary.ParseLibraryFolders(root));
    }

    [Fact]
    public void ParsesManifestFixtures()
    {
        Assert.Equal(
            new InstalledApp(1145350, "Hades II", FullyInstalled: true, LastPlayed: 1763300000,
                SizeOnDisk: 12884901888, UpdatePending: false),
            SteamLibrary.ParseManifest(Vdf.ParseFile(Fixtures.PathOf("appmanifest_1145350.acf"))));
        Assert.Equal(
            new InstalledApp(1086940, "Baldur's Gate 3", FullyInstalled: false, LastPlayed: 0,
                SizeOnDisk: 12884901888, UpdatePending: true),
            SteamLibrary.ParseManifest(Vdf.ParseFile(Fixtures.PathOf("appmanifest_1086940.acf"))));
    }

    [Fact]
    public void ManifestWithoutSizeOrFlagsHasNoSizeAndNoUpdate()
    {
        var app = SteamLibrary.ParseManifest(Vdf.Parse("\"AppState\" { \"appid\" \"10\" \"name\" \"X\" }"));

        Assert.NotNull(app);
        Assert.Null(app.SizeOnDisk);
        Assert.False(app.UpdatePending);
    }

    [Fact]
    public void ManifestWithoutNameOrAppIdIsIgnored()
    {
        Assert.Null(SteamLibrary.ParseManifest(Vdf.Parse("\"AppState\" { \"appid\" \"10\" }")));
        Assert.Null(SteamLibrary.ParseManifest(Vdf.Parse("\"AppState\" { \"name\" \"X\" }")));
        Assert.Null(SteamLibrary.ParseManifest(Vdf.Parse("\"Other\" { }")));
    }

    [Fact]
    public void FindsMainAndExtraLibrariesWithoutDuplicates()
    {
        using var steam = new TempDirectory();
        using var extra = new TempDirectory();
        steam.Write("steamapps/libraryfolders.vdf", LibraryFoldersVdf(steam.Path, extra.Path + "/"));

        Assert.Equal([steam.Path, extra.Path + "/"], SteamLibrary.FindLibraryFolders(steam.Path));
    }

    [Fact]
    public void MissingOrDamagedLibraryFoldersStillReturnsMainLibrary()
    {
        using var steam = new TempDirectory();
        Assert.Equal([steam.Path], SteamLibrary.FindLibraryFolders(steam.Path));

        steam.Write("steamapps/libraryfolders.vdf", "\"libraryfolders\" {");
        Assert.Equal([steam.Path], SteamLibrary.FindLibraryFolders(steam.Path));
    }

    [Fact]
    public void ScansManifestsAcrossLibrariesSkippingDamagedAndMissing()
    {
        using var steam = new TempDirectory();
        using var extra = new TempDirectory();
        steam.CopyFixture("appmanifest_1145350.acf", "steamapps/appmanifest_1145350.acf");
        steam.CopyFixture("appmanifest_228980.acf", "steamapps/appmanifest_228980.acf");
        steam.Write("steamapps/appmanifest_999.acf", "\"AppState\" {");
        extra.CopyFixture("appmanifest_570.acf", "steamapps/appmanifest_570.acf");
        extra.CopyFixture("appmanifest_1086940.acf", "steamapps/appmanifest_1086940.acf");

        var apps = SteamLibrary.ScanManifests([steam.Path, extra.Path, steam.Combine("unplugged")]);

        Assert.Equal(
            [570, 228980, 1086940, 1145350],
            apps.Select(a => a.AppId).Order());
        Assert.Equal("Dota 2", apps.Single(a => a.AppId == 570).Name);
    }

    internal static string LibraryFoldersVdf(params string[] paths)
    {
        var entries = paths.Select((path, i) =>
            $"\t\"{i}\"\n\t{{\n\t\t\"path\"\t\t\"{path.Replace("\\", "\\\\")}\"\n\t\t\"apps\"\n\t\t{{\n\t\t}}\n\t}}\n");
        return "\"libraryfolders\"\n{\n" + string.Concat(entries) + "}\n";
    }
}
