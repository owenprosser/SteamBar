namespace SteamBarAgent.Core.Steam;

/// <summary>Steam's per-user registry values (<c>HKCU\Software\Valve\Steam</c>); faked in tests.</summary>
public interface ISteamRegistry
{
    /// <summary>Steam install folder (<c>SteamPath</c>), or null if Steam is not installed.</summary>
    string? SteamPath { get; }

    /// <summary><c>RunningAppID</c>: the app ID of the game Steam is running, 0 when none.</summary>
    int RunningAppId { get; }

    /// <summary><c>ActiveProcess\ActiveUser</c>: 32-bit account ID of the signed-in user, 0 when signed out.</summary>
    uint ActiveUser { get; }
}
