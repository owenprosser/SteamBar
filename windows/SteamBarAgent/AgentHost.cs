using System.Net;
using Microsoft.AspNetCore.Builder;
using SteamBarAgent.Core.Api;
using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Platform;

namespace SteamBarAgent;

/// <summary>
/// Owns the config, the HTTP server and the 1-second <c>RunningAppID</c> poll that hands the desk back
/// to the Mac when a game launched from the Mac exits.
/// </summary>
internal sealed class AgentHost : IAsyncDisposable
{
    private static readonly TimeSpan PollInterval = TimeSpan.FromSeconds(1);

    private readonly ConfigStore _store = new(ConfigStore.DefaultPath);
    private readonly WindowsSteamRegistry _registry = new();
    private readonly GameExitWatcher _watcher = new();
    private readonly DeskSwitcher _desk;
    private readonly AgentServices _services;
    private readonly SemaphoreSlim _serverGate = new(1, 1);
    private readonly CancellationTokenSource _stopPolling = new();
    private AgentConfig _config = new();
    private WebApplication? _server;
    private int _serverPort;
    private Task? _polling;

    public AgentHost()
    {
        _desk = new DeskSwitcher(new Dxva2DisplaySwitcher(), new HidSharpHostSwitcher(), () => Config);
        _services = new AgentServices(
            () => Config,
            new WindowsSteamClient(_registry),
            new Core.Steam.SteamGameSource(_registry),
            new SystemNetworkInfo(),
            _watcher,
            _desk,
            TimeProvider.System);
    }

    /// <summary>Title, text and success flag of something the user should see (shown as a tray balloon).</summary>
    public event Action<string, string, bool>? Notify;

    public AgentConfig Config => Volatile.Read(ref _config);

    public string ConfigPath => _store.Path;

    public bool IsServing => _server is not null;

    /// <summary>
    /// Loads config.json (creating it on first run) and starts or restarts the server if needed.
    /// Also starts the game watcher the first time. Returns an error message, or null on success.
    /// </summary>
    public async Task<string?> ApplyConfigAsync()
    {
        _polling ??= Task.Run(PollAsync);
        AgentConfig config;
        try
        {
            config = _store.Load();
        }
        catch (Exception ex) when (ex is ConfigException or IOException or UnauthorizedAccessException)
        {
            AgentLog.Write(ex.Message);
            return ex.Message;
        }
        Volatile.Write(ref _config, config);

        await _serverGate.WaitAsync();
        try
        {
            if (_server is not null && _serverPort == config.Port)
            {
                return null; // token and switching settings are read live
            }
            await StopServerAsync();
            var server = AgentApi.Build(_services, IPAddress.Any, config.Port);
            try
            {
                await server.StartAsync();
            }
            catch (Exception ex)
            {
                await server.DisposeAsync();
                var message = $"Couldn't listen on port {config.Port}: {ex.Message}";
                AgentLog.Write(message);
                return message;
            }
            _server = server;
            _serverPort = config.Port;
            AgentLog.Write($"Listening on 0.0.0.0:{config.Port}");
            AgentLog.Write("If the Mac can't connect, check Windows Firewall (see README)");
            return null;
        }
        finally
        {
            _serverGate.Release();
        }
    }

    /// <summary>Manual "Switch Desk to Mac". Blocks on DDC/HID++; call off the UI thread.</summary>
    public SwitchReport SwitchToMac()
    {
        var report = _desk.SwitchTo(DeskSide.Mac);
        Log(report);
        return report;
    }

    private async Task PollAsync()
    {
        using var timer = new PeriodicTimer(PollInterval);
        try
        {
            while (await timer.WaitForNextTickAsync(_stopPolling.Token))
            {
                try
                {
                    if (_watcher.Observe(_registry.RunningAppId, TimeProvider.System.GetUtcNow()))
                    {
                        AgentLog.Write("Game launched from the Mac exited; switching desk to Mac");
                        var report = SwitchToMac();
                        Notify?.Invoke(report.Succeeded ? "Desk switched to Mac" : "Desk switch had problems", Describe(report), report.Succeeded);
                    }
                }
                catch (Exception ex)
                {
                    AgentLog.Write($"Game watcher: {ex}");
                }
            }
        }
        catch (OperationCanceledException)
        {
        }
    }

    public static string Describe(SwitchReport report) =>
        report.Succeeded ? "Display, keyboard and mouse switched." : string.Join(Environment.NewLine, report.Failures);

    private static void Log(SwitchReport report) =>
        AgentLog.Write(report.Succeeded
            ? $"Switched desk to {report.Side}"
            : $"Switched desk to {report.Side} with failures: {string.Join("; ", report.Failures)}");

    private async Task StopServerAsync()
    {
        if (_server is null)
        {
            return;
        }
        await _server.StopAsync();
        await _server.DisposeAsync();
        _server = null;
    }

    public async ValueTask DisposeAsync()
    {
        await _stopPolling.CancelAsync();
        if (_polling is not null)
        {
            await _polling;
        }
        await _serverGate.WaitAsync();
        try
        {
            await StopServerAsync();
        }
        finally
        {
            _serverGate.Release();
        }
        _stopPolling.Dispose();
    }
}
