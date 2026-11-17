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
        Application.Run(new TrayApp());
    }
}
