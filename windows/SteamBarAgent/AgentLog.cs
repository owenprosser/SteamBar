using System.Globalization;

namespace SteamBarAgent;

/// <summary>Appends timestamped lines to <c>%APPDATA%\SteamBarAgent\agent.log</c> (kept under ~1 MB).</summary>
internal static class AgentLog
{
    private const long MaxBytes = 1_000_000;
    private static readonly Lock Gate = new();

    public static string FilePath { get; } = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "SteamBarAgent", "agent.log");

    public static void Write(string message)
    {
        var line = $"{DateTimeOffset.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture)} {message}{Environment.NewLine}";
        lock (Gate)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(FilePath)!);
                if (File.Exists(FilePath) && new FileInfo(FilePath).Length > MaxBytes)
                {
                    File.Move(FilePath, FilePath + ".1", overwrite: true);
                }
                File.AppendAllText(FilePath, line);
            }
            catch (IOException)
            {
                // Logging must never take the agent down.
            }
            catch (UnauthorizedAccessException)
            {
            }
        }
    }
}
