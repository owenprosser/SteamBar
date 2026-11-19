using System.Text.Json;
using System.Text.Json.Serialization;

namespace SteamBarAgent.Core.Api;

/// <summary><c>GET /status</c>. <c>runningAppId</c> is omitted when no game is running.</summary>
public sealed record StatusResponse(
    bool Online,
    string Hostname,
    string MacAddress,
    bool SteamRunning,
    [property: JsonIgnore(Condition = JsonIgnoreCondition.WhenWritingNull)] int? RunningAppId);

/// <summary><c>POST /launch</c> body.</summary>
public sealed record LaunchRequest(int AppId);

/// <summary><c>POST /install</c> body.</summary>
public sealed record InstallRequest(int AppId);

/// <summary><c>POST /switch</c> body: <c>to</c> is "mac" or "pc".</summary>
public sealed record SwitchRequest(string? To);

/// <summary><c>POST /switch</c> reply: the side switched to and any steps that failed.</summary>
public sealed record SwitchResponse(string Switched, IReadOnlyList<string> Failures);

public static class AgentJson
{
    /// <summary>camelCase property names, case-insensitive reads (matches the Mac's JSONEncoder/Decoder keys).</summary>
    public static JsonSerializerOptions Options { get; } = new(JsonSerializerDefaults.Web);
}
