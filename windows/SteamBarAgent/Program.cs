namespace SteamBarAgent;

internal static class Program
{
    [STAThread]
    private static void Main()
    {
        using var mutex = new Mutex(initiallyOwned: true, @"Local\SteamBarAgent", out var isFirstInstance);
        if (!isFirstInstance)
        {
            MessageBox.Show("SteamBar Agent is already running (see the notification area).", "SteamBar Agent",
                MessageBoxButtons.OK, MessageBoxIcon.Information);
            return;
        }
        ApplicationConfiguration.Initialize();
        Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
        Application.ThreadException += (_, e) =>
        {
            AgentLog.Write($"Unhandled UI exception: {e.Exception}");
            MessageBox.Show($"SteamBar Agent hit an unexpected error and is still running:\n{e.Exception.Message}",
                "SteamBar Agent", MessageBoxButtons.OK, MessageBoxIcon.Error);
        };
        AppDomain.CurrentDomain.UnhandledException += (_, e) => AgentLog.Write($"Unhandled exception: {e.ExceptionObject}");
        Application.Run(new TrayApp());
    }
}
