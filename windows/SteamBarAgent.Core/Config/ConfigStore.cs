using System.Text.Json;

namespace SteamBarAgent.Core.Config;

public sealed class ConfigException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Loads and saves <see cref="AgentConfig"/> as JSON.</summary>
public sealed class ConfigStore(string path)
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        WriteIndented = true,
        ReadCommentHandling = JsonCommentHandling.Skip,
        AllowTrailingCommas = true,
    };

    public string Path { get; } = path;

    /// <summary><c>%APPDATA%\SteamBarAgent\config.json</c> (the platform equivalent elsewhere).</summary>
    public static string DefaultPath => System.IO.Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "SteamBarAgent", "config.json");

    /// <summary>Reads the config, first writing the defaults if the file does not exist yet.</summary>
    /// <exception cref="ConfigException">The file is unreadable, not valid JSON, or has invalid values.</exception>
    public AgentConfig Load()
    {
        if (!File.Exists(Path))
        {
            var defaults = new AgentConfig();
            Save(defaults);
            return defaults;
        }
        AgentConfig? config;
        try
        {
            config = JsonSerializer.Deserialize<AgentConfig>(File.ReadAllText(Path), JsonOptions);
        }
        catch (Exception ex) when (ex is JsonException or IOException or UnauthorizedAccessException)
        {
            throw new ConfigException($"Couldn't read {Path}: {ex.Message}", ex);
        }
        if (config is null)
        {
            throw new ConfigException($"{Path} is empty.");
        }
        config = config with { Token = config.Token?.Trim() ?? "", Devices = config.Devices ?? [] };
        var errors = config.Validate();
        if (errors.Count > 0)
        {
            throw new ConfigException($"{Path}: {string.Join("; ", errors)}");
        }
        return config;
    }

    public void Save(AgentConfig config)
    {
        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(Path)!);
        File.WriteAllText(Path, JsonSerializer.Serialize(config, JsonOptions));
    }
}
