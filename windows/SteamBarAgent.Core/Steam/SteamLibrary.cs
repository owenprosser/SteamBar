namespace SteamBarAgent.Core.Steam;

/// <summary>A game with an <c>appmanifest_&lt;appid&gt;.acf</c> in one of the Steam library folders.</summary>
public sealed record InstalledApp(
    int AppId, string Name, bool FullyInstalled, long LastPlayed, long? SizeOnDisk = null, bool UpdatePending = false);

/// <summary>Library folders (<c>steamapps/libraryfolders.vdf</c>) and the app manifests inside them.</summary>
public static class SteamLibrary
{
    /// <summary>Bit 2 of AppState.StateFlags: the app is fully installed (not downloading or partially installed).</summary>
    private const int FullyInstalledFlag = 4;

    /// <summary>Bit 1 of AppState.StateFlags: Steam has an update to download for the app.</summary>
    private const int UpdateRequiredFlag = 2;

    /// <summary>
    /// Library paths listed in a parsed libraryfolders.vdf. Handles the current layout
    /// (<c>"0" { "path" "…" }</c>) and the legacy one (<c>"1" "D:\\SteamLibrary"</c>).
    /// </summary>
    public static IReadOnlyList<string> ParseLibraryFolders(VdfNode root)
    {
        var folders = root["libraryfolders"];
        if (folders is null)
        {
            return [];
        }
        var paths = new List<string>();
        foreach (var (key, node) in folders.Children)
        {
            if (!int.TryParse(key, out _))
            {
                continue; // TimeNextStatsReport, ContentStatsID, …
            }
            var path = node.IsObject ? node["path"]?.Value : node.Value;
            if (!string.IsNullOrWhiteSpace(path))
            {
                paths.Add(path);
            }
        }
        return paths;
    }

    /// <summary>The Steam install folder followed by every other library folder, without duplicates.</summary>
    public static IReadOnlyList<string> FindLibraryFolders(string steamPath)
    {
        var all = new List<string> { steamPath };
        var vdf = Path.Combine(steamPath, "steamapps", "libraryfolders.vdf");
        if (File.Exists(vdf))
        {
            try
            {
                all.AddRange(ParseLibraryFolders(Vdf.ParseFile(vdf)));
            }
            catch (Exception ex) when (ex is FormatException or IOException or UnauthorizedAccessException)
            {
                // A damaged libraryfolders.vdf still leaves the main library usable.
            }
        }
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        return all.Where(path => seen.Add(Normalize(path))).ToList();
    }

    /// <summary>Parses one appmanifest; null if it lacks an appid or name.</summary>
    public static InstalledApp? ParseManifest(VdfNode root)
    {
        var state = root["AppState"];
        var appId = state?.GetLong("appid");
        var name = state?["name"]?.Value;
        if (state is null || appId is null or <= 0 or > int.MaxValue || string.IsNullOrWhiteSpace(name))
        {
            return null;
        }
        var flags = state.GetLong("StateFlags");
        var fullyInstalled = flags is null || (flags.Value & FullyInstalledFlag) != 0;
        var updatePending = flags is not null && (flags.Value & UpdateRequiredFlag) != 0;
        return new InstalledApp(
            (int)appId.Value, name, fullyInstalled, state.GetLong("LastPlayed") ?? 0,
            state.GetLong("SizeOnDisk"), updatePending);
    }

    /// <summary>Every readable appmanifest in the given libraries; first occurrence of an app ID wins.</summary>
    public static IReadOnlyList<InstalledApp> ScanManifests(IEnumerable<string> libraryFolders)
    {
        var apps = new Dictionary<int, InstalledApp>();
        foreach (var library in libraryFolders)
        {
            var steamapps = Path.Combine(library, "steamapps");
            if (!Directory.Exists(steamapps))
            {
                continue; // e.g. an unplugged drive
            }
            foreach (var file in Directory.EnumerateFiles(steamapps, "appmanifest_*.acf"))
            {
                try
                {
                    if (ParseManifest(Vdf.ParseFile(file)) is { } app)
                    {
                        apps.TryAdd(app.AppId, app);
                    }
                }
                catch (Exception ex) when (ex is FormatException or IOException or UnauthorizedAccessException)
                {
                    // Skip a manifest Steam is rewriting or that is damaged.
                }
            }
        }
        return apps.Values.ToList();
    }

    private static string Normalize(string path) =>
        path.Replace('\\', '/').TrimEnd('/');
}
