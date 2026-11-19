using System.Text.Json.Serialization;

namespace SteamBarAgent.Core.Steam;

/// <summary>One entry of <c>GET /games</c>. <c>sizeOnDisk</c> is omitted when the manifest has none.</summary>
public sealed record GameInfo(
    int AppId,
    string Name,
    long LastPlayed,
    bool Installed,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] long? SizeOnDisk = null,
    bool UpdatePending = false);

/// <summary>The PC's games and their icons, as served by the agent API.</summary>
public interface IGameSource
{
    /// <summary>Games, most recently played first; empty if Steam is not installed.</summary>
    IReadOnlyList<GameInfo> Games();

    /// <summary>Path of the game's icon file, or null if Steam has none cached.</summary>
    string? IconPath(int appId);
}

/// <summary>
/// Games from local Steam data: every app with a manifest in any library folder (the manifest supplies
/// the name), with <c>LastPlayed</c> from the active user's localconfig.vdf, falling back to the manifest's.
/// Played games that are no longer installed are omitted because their names are not stored locally;
/// the Mac fills those in from the Steam Web API.
/// </summary>
public sealed class SteamGameSource(ISteamRegistry registry) : IGameSource
{
    public IReadOnlyList<GameInfo> Games()
    {
        if (registry.SteamPath is not { } steamPath || !Directory.Exists(steamPath))
        {
            return [];
        }
        var apps = SteamLibrary.ScanManifests(SteamLibrary.FindLibraryFolders(steamPath));
        var lastPlayed = SteamUsers.SelectAccount(steamPath, registry.ActiveUser) is { } account
            ? LocalConfig.LastPlayed(steamPath, account)
            : new Dictionary<int, long>();
        return apps
            .Select(app => new GameInfo(
                app.AppId,
                app.Name,
                Math.Max(lastPlayed.GetValueOrDefault(app.AppId), app.LastPlayed),
                app.FullyInstalled,
                app.SizeOnDisk,
                app.UpdatePending))
            .OrderByDescending(game => game.LastPlayed)
            .ThenBy(game => game.Name, StringComparer.OrdinalIgnoreCase)
            .ToList();
    }

    public string? IconPath(int appId) =>
        registry.SteamPath is { } steamPath ? SteamIconLocator.Find(steamPath, appId) : null;
}
