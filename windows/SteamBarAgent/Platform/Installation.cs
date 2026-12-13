using Microsoft.Win32;
using SteamBarAgent.Core.Updates;

namespace SteamBarAgent.Platform;

/// <summary>This build's version and whether it is the copy the installer put on the PC.</summary>
internal static class Installation
{
    /// <summary>Must match <c>AppId</c> in <c>windows/installer/SteamBarAgent.iss</c>.</summary>
    private const string UninstallKey =
        @"Software\Microsoft\Windows\CurrentVersion\Uninstall\{2C0A02F3-3AB0-480F-B713-4E156A814C72}_is1";

    /// <summary>
    /// From the release tag (the workflow passes <c>-p:Version</c>); 0.0.0 for local builds.
    /// </summary>
    public static Version Version { get; } =
        ReleaseAssets.Normalize(typeof(Installation).Assembly.GetName().Version ?? new Version(0, 0, 0));

    public static bool IsDevelopmentBuild => Version == new Version(0, 0, 0);

    public static string VersionText => IsDevelopmentBuild ? "development build" : $"version {Version.ToString(3)}";

    /// <summary>
    /// True when this exe is in the folder the installer recorded, so running a newer installer
    /// replaces it. A portable copy elsewhere is updated by downloading it from the release page.
    /// </summary>
    public static bool IsInstalledCopy
    {
        get
        {
            using var key = Registry.CurrentUser.OpenSubKey(UninstallKey);
            if (key?.GetValue("InstallLocation") is not string location || Environment.ProcessPath is not { } exe)
            {
                return false;
            }
            return string.Equals(
                Path.TrimEndingDirectorySeparator(Path.GetFullPath(location)),
                Path.GetDirectoryName(Path.GetFullPath(exe)),
                StringComparison.OrdinalIgnoreCase);
        }
    }
}
