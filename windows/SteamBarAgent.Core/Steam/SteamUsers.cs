using System.Globalization;

namespace SteamBarAgent.Core.Steam;

/// <summary>Picks the Steam account whose <c>userdata/&lt;accountId&gt;</c> folder holds the play history.</summary>
public static class SteamUsers
{
    /// <summary>SteamID64 of account ID 0 (individual account, public universe).</summary>
    public const ulong SteamId64Base = 76561197960265728;

    /// <summary>
    /// In order: the registry's active user (if their userdata folder exists); the <c>MostRecent</c> user
    /// in <c>config/loginusers.vdf</c>, else the one with the latest <c>Timestamp</c>; the only userdata
    /// folder if there is exactly one. Null if none of these apply.
    /// </summary>
    public static uint? SelectAccount(string steamPath, uint activeUser)
    {
        var userdata = Path.Combine(steamPath, "userdata");
        if (activeUser != 0 && Directory.Exists(Path.Combine(userdata, activeUser.ToString(CultureInfo.InvariantCulture))))
        {
            return activeUser;
        }
        if (FromLoginUsers(Path.Combine(steamPath, "config", "loginusers.vdf")) is { } recent)
        {
            return recent;
        }
        if (!Directory.Exists(userdata))
        {
            return null;
        }
        var accounts = Directory.EnumerateDirectories(userdata)
            .Select(Path.GetFileName)
            .Select(name => uint.TryParse(name, NumberStyles.None, CultureInfo.InvariantCulture, out var id) ? id : 0)
            .Where(id => id != 0)
            .ToList();
        return accounts.Count == 1 ? accounts[0] : null;
    }

    public static uint? AccountIdFromSteamId64(string steamId64) =>
        ulong.TryParse(steamId64, NumberStyles.None, CultureInfo.InvariantCulture, out var id)
        && id > SteamId64Base && id - SteamId64Base <= uint.MaxValue
            ? (uint)(id - SteamId64Base)
            : null;

    private static uint? FromLoginUsers(string path)
    {
        if (!File.Exists(path))
        {
            return null;
        }
        VdfNode root;
        try
        {
            root = Vdf.ParseFile(path);
        }
        catch (Exception ex) when (ex is FormatException or IOException or UnauthorizedAccessException)
        {
            return null;
        }
        var users = root["users"]?.Children ?? [];
        var best = users
            .Select(user => (
                Account: AccountIdFromSteamId64(user.Key),
                MostRecent: user.Value["MostRecent"]?.Value == "1",
                Timestamp: user.Value.GetLong("Timestamp") ?? 0))
            .Where(user => user.Account is not null)
            .OrderByDescending(user => user.MostRecent)
            .ThenByDescending(user => user.Timestamp)
            .FirstOrDefault();
        return best.Account;
    }
}
