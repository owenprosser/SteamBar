using System.Globalization;

namespace SteamBarAgent.Core.Steam;

/// <summary>Reads <c>userdata/&lt;accountId&gt;/config/localconfig.vdf</c>.</summary>
public static class LocalConfig
{
    /// <summary>App ID → <c>LastPlayed</c> (Unix seconds) from <c>UserLocalConfigStore/Software/Valve/Steam/apps</c>.</summary>
    public static IReadOnlyDictionary<int, long> LastPlayed(VdfNode root)
    {
        var result = new Dictionary<int, long>();
        var apps = root.Path("UserLocalConfigStore", "Software", "Valve", "Steam", "apps");
        foreach (var (key, app) in apps?.Children ?? [])
        {
            if (int.TryParse(key, NumberStyles.None, CultureInfo.InvariantCulture, out var appId)
                && app.GetLong("LastPlayed") is > 0 and var lastPlayed)
            {
                result[appId] = lastPlayed;
            }
        }
        return result;
    }

    /// <summary>Last-played times for an account; empty if the file is missing or unreadable.</summary>
    public static IReadOnlyDictionary<int, long> LastPlayed(string steamPath, uint accountId)
    {
        var path = Path.Combine(steamPath, "userdata", accountId.ToString(CultureInfo.InvariantCulture), "config", "localconfig.vdf");
        try
        {
            return File.Exists(path) ? LastPlayed(Vdf.ParseFile(path)) : new Dictionary<int, long>();
        }
        catch (Exception ex) when (ex is FormatException or IOException or UnauthorizedAccessException)
        {
            return new Dictionary<int, long>();
        }
    }
}
