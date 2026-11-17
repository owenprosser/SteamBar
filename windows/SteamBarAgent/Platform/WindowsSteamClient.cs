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

    public void Launch(int appId)
    {
        var url = "steam://rungameid/" + appId.ToString(CultureInfo.InvariantCulture);
        using var process = Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
    }
}
