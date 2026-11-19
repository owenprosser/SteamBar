using System.Diagnostics;
using System.Globalization;
using SteamBarAgent.Core.Api;
using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Platform;

public sealed class WindowsSteamClient(ISteamRegistry registry) : ISteamClient
{
    public bool IsRunning
    {
        get
        {
            var processes = Process.GetProcessesByName("steam");
            foreach (var process in processes)
            {
                process.Dispose();
            }
            return processes.Length > 0;
        }
    }

    public int RunningAppId => registry.RunningAppId;

    public void Launch(int appId) => Open("steam://rungameid/" + appId.ToString(CultureInfo.InvariantCulture));

    public void Install(int appId) => Open("steam://install/" + appId.ToString(CultureInfo.InvariantCulture));

    private static void Open(string url)
    {
        using var process = Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    }
}
