using System.ComponentModel;
using System.Diagnostics;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Core.Updates;
using SteamBarAgent.Platform;

namespace SteamBarAgent;

/// <summary>Notification-area icon and menu; the agent has no windows.</summary>
internal sealed class TrayApp : ApplicationContext
{
    private readonly AgentHost _host = new();
    private readonly NotifyIcon _icon;
    private readonly ToolStripMenuItem _startAtLogin;
    private readonly SynchronizationContext _ui;

    // Updates: checked 10 minutes after startup, then daily; installing is always a menu click.
    private static readonly TimeSpan FirstUpdateCheck = TimeSpan.FromMinutes(10);
    private static readonly TimeSpan UpdateCheckInterval = TimeSpan.FromDays(1);
    private readonly HttpClient _http = new() { Timeout = TimeSpan.FromMinutes(10) };
    private readonly System.Windows.Forms.Timer _updateTimer = new();
    private readonly ToolStripMenuItem _updateItem;
    private readonly ToolStripSeparator _updateSeparator = new() { Visible = false };
    private AvailableUpdate? _available;
    private Version? _notifiedVersion;
    private bool _updating;

    public TrayApp()
    {
        _startAtLogin = new ToolStripMenuItem("Start at Login", null, (_, _) => ToggleStartAtLogin());
        _updateItem = new ToolStripMenuItem("Update", null, async (_, _) => await InstallUpdateAsync()) { Visible = false };
        _updateItem.Font = new Font(_updateItem.Font, FontStyle.Bold);
        var menu = new ContextMenuStrip();
        menu.Items.Add(_updateItem);
        menu.Items.Add(_updateSeparator);
        menu.Items.Add("Switch Desk to Mac", null, async (_, _) => await SwitchToMacAsync());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(_startAtLogin);
        menu.Items.Add("Open Config", null, (_, _) => OpenConfig());
        menu.Items.Add("Reload Config", null, async (_, _) => await ApplyConfigAsync(reload: true));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(new ToolStripMenuItem($"SteamBar Agent {Installation.VersionText}") { Enabled = false });
        menu.Items.Add("Check for Updates", null, async (_, _) => await CheckForUpdatesAsync(manual: true));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Quit", null, (_, _) => Quit());
        menu.Opening += (_, _) =>
        {
            try
            {
                _startAtLogin.Checked = StartAtLogin.IsEnabled;
            }
            catch (Exception ex)
            {
                AgentLog.Write($"Read Start at Login: {ex}");
            }
        };

        // The menu is a Control, so WinForms has installed its synchronization context by now.
        _ui = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();

        _icon = new NotifyIcon
        {
            Icon = LoadAppIcon(),
            Text = "SteamBar Agent",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _host.Notify += (title, text, succeeded) =>
            _ui.Post(_ => ShowBalloon(title, text, succeeded ? ToolTipIcon.Info : ToolTipIcon.Warning), null);

        try
        {
            StartAtLogin.RefreshPath();
        }
        catch (Exception ex)
        {
            AgentLog.Write($"Refresh Start at Login path: {ex}");
        }
        _ = ApplyConfigAsync(reload: false);

        AgentLog.Write($"SteamBar Agent {Installation.VersionText} started");
        if (!Installation.IsDevelopmentBuild)
        {
            _updateTimer.Interval = (int)FirstUpdateCheck.TotalMilliseconds;
            _updateTimer.Tick += async (_, _) =>
            {
                _updateTimer.Interval = (int)UpdateCheckInterval.TotalMilliseconds;
                await CheckForUpdatesAsync(manual: false);
            };
            _updateTimer.Start();
        }
    }

    /// <summary>
    /// Asks GitHub for a newer release. Automatic checks stay quiet unless one is found (and then
    /// mention each version once); a manual check always reports its result.
    /// </summary>
    private async Task CheckForUpdatesAsync(bool manual)
    {
        if (_updating)
        {
            return;
        }
        AvailableUpdate? update;
        try
        {
            update = await new UpdateChecker(_http).CheckAsync(Installation.Version);
        }
        catch (UpdateException ex)
        {
            AgentLog.Write($"Update check: {ex.Message}");
            if (manual)
            {
                ShowBalloon("Couldn't check for updates", ex.Message, ToolTipIcon.Warning);
            }
            return;
        }

        _available = update;
        _updateItem.Visible = _updateSeparator.Visible = update is not null;
        if (update is null)
        {
            if (manual)
            {
                ShowBalloon("SteamBar Agent is up to date", $"You have {Installation.VersionText}.", ToolTipIcon.Info);
            }
            return;
        }
        var version = update.Version.ToString(3);
        _updateItem.Text = $"Update to {version}";
        AgentLog.Write($"Update available: {version}");
        if (manual || _notifiedVersion != update.Version)
        {
            _notifiedVersion = update.Version;
            ShowBalloon($"SteamBar Agent {version} is available", $"Choose Update to {version} in the tray menu.", ToolTipIcon.Info);
        }
    }

    /// <summary>
    /// Downloads and verifies the installer, runs it silently and quits; the installer replaces the exe
    /// and starts the new version. A portable copy (not where the installer put it) opens the release page instead.
    /// </summary>
    private async Task InstallUpdateAsync()
    {
        if (_available is not { } update || _updating)
        {
            return;
        }
        if (!Installation.IsInstalledCopy)
        {
            OpenUrl(update.ReleasePage);
            return;
        }

        _updating = true;
        _updateItem.Enabled = false;
        _updateItem.Text = $"Downloading {update.Version.ToString(3)}…";
        try
        {
            var directory = Path.Combine(Path.GetTempPath(), "SteamBarAgent-update");
            var installer = await new UpdateDownloader(_http).DownloadAsync(update, directory);
            AgentLog.Write($"Running {installer}");
            // /RELAUNCH is ours (see the .iss): start the agent again once the files are replaced.
            Process.Start(new ProcessStartInfo(installer, "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /RELAUNCH")
            {
                UseShellExecute = false,
            })?.Dispose();
        }
        catch (Exception ex) when (ex is UpdateException or Win32Exception or IOException or UnauthorizedAccessException)
        {
            AgentLog.Write($"Update: {ex}");
            ShowBalloon("Update failed", ex.Message, ToolTipIcon.Error);
            _updating = false;
            _updateItem.Enabled = true;
            _updateItem.Text = $"Update to {update.Version.ToString(3)}";
            return;
        }
        Quit();
    }

    private void OpenUrl(Uri url)
    {
        try
        {
            Process.Start(new ProcessStartInfo(url.ToString()) { UseShellExecute = true })?.Dispose();
        }
        catch (Win32Exception ex)
        {
            AgentLog.Write($"Open {url}: {ex}");
            ShowBalloon("Couldn't open the browser", url.ToString(), ToolTipIcon.Warning);
        }
    }

    private async Task ApplyConfigAsync(bool reload)
    {
        string? error;
        try
        {
            error = await _host.ApplyConfigAsync();
        }
        catch (Exception ex)
        {
            AgentLog.Write($"Apply config: {ex}");
            error = ex.Message;
        }
        _icon.Text = !_host.IsServing ? "SteamBar Agent (not listening)"
            : !_host.Config.HasToken ? "SteamBar Agent (no token)"
            : $"SteamBar Agent (port {_host.Config.Port})";
        if (error is not null)
        {
            ShowBalloon("SteamBar Agent: config problem", error, ToolTipIcon.Error);
        }
        else if (!_host.Config.HasToken)
        {
            ShowBalloon("SteamBar Agent: no token",
                "Choose Open Config, paste the token from the Mac (Settings › PC) into \"token\", save, then Reload Config.",
                ToolTipIcon.Warning);
        }
        else if (reload)
        {
            ShowBalloon("SteamBar Agent", "Config reloaded.", ToolTipIcon.Info);
        }
    }

    private async Task SwitchToMacAsync()
    {
        SwitchReport report;
        try
        {
            report = await Task.Run(_host.SwitchToMac);
        }
        catch (Exception ex)
        {
            AgentLog.Write($"Switch to Mac: {ex}");
            ShowBalloon("Desk switch had problems", ex.Message, ToolTipIcon.Error);
            return;
        }
        ShowBalloon(report.Succeeded ? "Desk switched to Mac" : "Desk switch had problems",
            AgentHost.Describe(report), report.Succeeded ? ToolTipIcon.Info : ToolTipIcon.Warning);
    }

    private void ToggleStartAtLogin()
    {
        try
        {
            StartAtLogin.Set(!StartAtLogin.IsEnabled);
        }
        catch (Exception ex) when (ex is UnauthorizedAccessException or System.Security.SecurityException or IOException)
        {
            ShowBalloon("Start at Login", ex.Message, ToolTipIcon.Error);
        }
    }

    private void OpenConfig()
    {
        try
        {
            Process.Start(new ProcessStartInfo(_host.ConfigPath) { UseShellExecute = true })?.Dispose();
        }
        catch (Win32Exception)
        {
            // No app is associated with .json files.
            try
            {
                Process.Start(new ProcessStartInfo("notepad.exe", $"\"{_host.ConfigPath}\""))?.Dispose();
            }
            catch (Exception ex)
            {
                AgentLog.Write($"Open config in notepad: {ex}");
                ShowBalloon("Open Config", $"Couldn't open {_host.ConfigPath}: {ex.Message}", ToolTipIcon.Error);
            }
        }
    }

    // The tray wants the small-icon size for this DPI; the .ico carries frames from 16 to 256 px.
    private static Icon LoadAppIcon()
    {
        using var stream = typeof(TrayApp).Assembly.GetManifestResourceStream("AppIcon.ico");
        return stream is null ? SystemIcons.Application : new Icon(stream, SystemInformation.SmallIconSize);
    }

    private void ShowBalloon(string title, string text, ToolTipIcon icon) =>
        _icon.ShowBalloonTip(5000, title, text.Length > 250 ? text[..249] + "…" : text, icon);

    private void Quit()
    {
        _updateTimer.Stop();
        _icon.Visible = false;
        // Stop the server off the UI thread so its shutdown can't deadlock on this thread's context.
        try
        {
            Task.Run(() => _host.DisposeAsync().AsTask()).Wait(TimeSpan.FromSeconds(5));
        }
        catch (Exception ex)
        {
            AgentLog.Write($"Quit: {ex}");
        }
        ExitThread();
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _icon.Dispose();
            _updateTimer.Dispose();
            _http.Dispose();
        }
        base.Dispose(disposing);
    }
}
