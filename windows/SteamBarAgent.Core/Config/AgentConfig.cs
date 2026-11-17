using System.Text.Json.Serialization;

namespace SteamBarAgent.Core.Config;

/// <summary>A Logitech device that follows the desk, and its Easy-Switch channel (1–3) on each machine.</summary>
public sealed record DeviceConfig
{
    public string Name { get; init; } = "";

    [JsonConverter(typeof(HexNumberConverter))]
    public int ProductId { get; init; }

    public int MacChannel { get; init; } = 1;

    public int PcChannel { get; init; } = 2;

    public bool Enabled { get; init; }
}

/// <summary>Contents of <c>%APPDATA%\SteamBarAgent\config.json</c>.</summary>
public sealed record AgentConfig
{
    public const int DefaultPort = 47830;

    /// <summary>Shared secret generated on the Mac. Empty means every request is rejected.</summary>
    public string Token { get; init; } = "";

    public int Port { get; init; } = DefaultPort;

    /// <summary>Monitor input code (VCP 0x60 value) of the Mac's input.</summary>
    [JsonConverter(typeof(HexNumberConverter))]
    public int MacInput { get; init; } = 0x0F;

    /// <summary>Monitor input code (VCP 0x60 value) of the PC's input.</summary>
    [JsonConverter(typeof(HexNumberConverter))]
    public int PcInput { get; init; } = 0x11;

    public IReadOnlyList<DeviceConfig> Devices { get; init; } = DefaultDevices;

    public static IReadOnlyList<DeviceConfig> DefaultDevices { get; } =
    [
        new DeviceConfig { Name = "MX Keys", ProductId = 0xB35B, MacChannel = 1, PcChannel = 2, Enabled = true },
        new DeviceConfig { Name = "MX Master 3S", ProductId = 0xB034, MacChannel = 1, PcChannel = 2, Enabled = false },
    ];

    public bool HasToken => !string.IsNullOrWhiteSpace(Token);

    /// <summary>Human-readable problems; empty when the config is usable.</summary>
    public IReadOnlyList<string> Validate()
    {
        var errors = new List<string>();
        if (Port is < 1 or > 65535)
        {
            errors.Add($"port {Port} must be 1–65535");
        }
        if (MacInput is < 0 or > 0xFFFF)
        {
            errors.Add($"macInput {MacInput} must be 0x00–0xFFFF");
        }
        if (PcInput is < 0 or > 0xFFFF)
        {
            errors.Add($"pcInput {PcInput} must be 0x00–0xFFFF");
        }
        for (var i = 0; i < Devices.Count; i++)
        {
            var device = Devices[i];
            if (device is null)
            {
                errors.Add($"devices[{i}]: device entry is null");
                continue;
            }
            var label = string.IsNullOrWhiteSpace(device.Name) ? $"devices[{i}]" : device.Name;
            if (device.ProductId is < 0 or > 0xFFFF)
            {
                errors.Add($"{label}: productId must be 0x0000–0xFFFF");
            }
            if (device.MacChannel is < 1 or > 3)
            {
                errors.Add($"{label}: macChannel must be 1–3");
            }
            if (device.PcChannel is < 1 or > 3)
            {
                errors.Add($"{label}: pcChannel must be 1–3");
            }
        }
        return errors;
    }
}
