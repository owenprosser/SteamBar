using System.ComponentModel;
using System.Diagnostics;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Platform;

namespace SteamBarAgent;

/// <summary>Notification-area icon and menu; the agent has no windows.</summary>
internal sealed class TrayApp : ApplicationContext
{
    private readonly AgentHost _host = new();
    private readonly NotifyIcon _icon;
    private readonly ToolStripMenuItem _startAtLogin;
    private readonly SynchronizationContext _ui;

    public TrayApp()
    {
        _startAtLogin = new ToolStripMenuItem("Start at Login", null, (_, _) => ToggleStartAtLogin());
        var menu = new ContextMenuStrip();
        menu.Items.Add("Switch Desk to Mac", null, async (_, _) => await SwitchToMacAsync());
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add(_startAtLogin);
        menu.Items.Add("Open Config", null, (_, _) => OpenConfig());
        menu.Items.Add("Reload Config", null, async (_, _) => await ApplyConfigAsync(reload: true));
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("Quit", null, (_, _) => Quit());
        menu.Opening += (_, _) => _startAtLogin.Checked = StartAtLogin.IsEnabled;

        // The menu is a Control, so WinForms has installed its synchronization context by now.
        _ui = SynchronizationContext.Current ?? new WindowsFormsSynchronizationContext();

        _icon = new NotifyIcon
        {
            Icon = SystemIcons.Application,
            Text = "SteamBar Agent",
            ContextMenuStrip = menu,
            Visible = true,
        };
        _host.Notify += (title, text) => _ui.Post(_ => ShowBalloon(title, text, ToolTipIcon.Info), null);

        StartAtLogin.RefreshPath();
        _ = ApplyConfigAsync(reload: false);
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
        _icon.Text = _host.IsServing ? $"SteamBar Agent (port {_host.Config.Port})" : "SteamBar Agent (not listening)";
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
            Process.Start(new ProcessStartInfo("notepad.exe", $"\"{_host.ConfigPath}\""))?.Dispose();
        }
    }

    private void ShowBalloon(string title, string text, ToolTipIcon icon) =>
        _icon.ShowBalloonTip(5000, title, text.Length > 250 ? text[..249] + "…" : text, icon);

    private void Quit()
    {
        _icon.Visible = false;
        // Stop the server off the UI thread so its shutdown can't deadlock on this thread's context.
        Task.Run(() => _host.DisposeAsync().AsTask()).Wait(TimeSpan.FromSeconds(5));
        ExitThread();
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            _icon.Dispose();
        }
        base.Dispose(disposing);
    }
}
