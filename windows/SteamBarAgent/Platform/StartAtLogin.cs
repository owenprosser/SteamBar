using Microsoft.Win32;

namespace SteamBarAgent.Platform;

/// <summary>The <c>HKCU\Software\Microsoft\Windows\CurrentVersion\Run</c> entry that starts the agent at login.</summary>
public static class StartAtLogin
{
    private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
    private const string ValueName = "SteamBarAgent";

    private static string Command => $"\"{Environment.ProcessPath}\"";

    public static bool IsEnabled
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(RunKey);
            return key?.GetValue(ValueName) is string;
        }
    }

    public static void Set(bool enabled)
    {
        using var key = Registry.CurrentUser.CreateSubKey(RunKey);
        if (enabled)
        {
            key.SetValue(ValueName, Command);
        }
        else
        {
            key.DeleteValue(ValueName, throwOnMissingValue: false);
        }
    }

    /// <summary>Points an existing entry at this executable, in case it was moved.</summary>
    public static void RefreshPath()
    {
        if (IsEnabled)
        {
            Set(true);
        }
    }
}
