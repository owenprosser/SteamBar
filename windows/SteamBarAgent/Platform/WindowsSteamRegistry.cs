using Microsoft.Win32;
using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Platform;

/// <summary>Reads <c>HKCU\Software\Valve\Steam</c> fresh on every access (Steam rewrites it while running).</summary>
public sealed class WindowsSteamRegistry : ISteamRegistry
{
    private const string SteamKey = @"Software\Valve\Steam";

    public string? SteamPath
    {
        get
        {
            using var user = Registry.CurrentUser.OpenSubKey(SteamKey);
            if (user?.GetValue("SteamPath") is string { Length: > 0 } path)
            {
                return Path.GetFullPath(path); // stored with forward slashes, e.g. c:/program files (x86)/steam
            }
            using var machine = Registry.LocalMachine.OpenSubKey(@"SOFTWARE\WOW6432Node\Valve\Steam");
            return machine?.GetValue("InstallPath") as string is { Length: > 0 } install ? install : null;
        }
    }

    public int RunningAppId => ReadDword(SteamKey, "RunningAppID");

    public uint ActiveUser => unchecked((uint)ReadDword(SteamKey + @"\ActiveProcess", "ActiveUser"));

    private static int ReadDword(string keyPath, string name)
    {
        using var key = Registry.CurrentUser.OpenSubKey(keyPath);
        return key?.GetValue(name) is int value ? value : 0;
    }
}
