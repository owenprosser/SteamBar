using System.Net;
using System.Text.Json;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Logging;
using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Core.Api;

/// <summary>Steam as seen by the agent: running state and launching.</summary>
public interface ISteamClient
{
    bool IsRunning { get; }

    /// <summary>App ID of the running game, 0 when none.</summary>
    int RunningAppId { get; }

    /// <summary>Asks Steam to start the game (<c>steam://rungameid/&lt;appId&gt;</c>).</summary>
    void Launch(int appId);

    /// <summary>Asks Steam to install the game (<c>steam://install/&lt;appId&gt;</c>); Steam shows its install dialog.</summary>
    void Install(int appId);
}

/// <summary>Everything the HTTP endpoints need.</summary>
public sealed record AgentServices(
    Func<AgentConfig> Config,
    ISteamClient Steam,
    IGameSource Games,
    INetworkInfo Network,
    GameExitWatcher Watcher,
    DeskSwitcher Desk,
    TimeProvider Time);

/// <summary>The agent HTTP API consumed by the Mac app (see the spec's "Agent HTTP API" table).</summary>
public static class AgentApi
{
    /// <summary>Builds (but does not start) the Kestrel server listening on <paramref name="address"/>:<paramref name="port"/>.</summary>
    public static WebApplication Build(AgentServices services, IPAddress address, int port)
    {
        var builder = WebApplication.CreateSlimBuilder(new WebApplicationOptions { ContentRootPath = AppContext.BaseDirectory });
        builder.Logging.ClearProviders();
        builder.WebHost.UseKestrel(options => options.Listen(address, port));
        var app = builder.Build();
        Map(app, services);
        return app;
    }

    public static void Map(WebApplication app, AgentServices services)
    {
        // Runs before routing, so unknown paths are rejected too until a valid token is presented.
        app.Use(async (context, next) =>
        {
            if (!TokenValidator.IsAuthorized(services.Config().Token, context.Request.Headers.Authorization.ToString()))
            {
                context.Response.StatusCode = StatusCodes.Status401Unauthorized;
                context.Response.Headers.WWWAuthenticate = "Bearer";
                return;
            }
            await next(context);
        });

        app.MapGet("/status", (HttpContext context) =>
        {
            var running = services.Steam.RunningAppId;
            return Results.Json(
                new StatusResponse(
                    Online: true,
                    Hostname: services.Network.HostName,
                    MacAddress: services.Network.MacAddressFor(context.Connection.LocalIpAddress),
                    SteamRunning: services.Steam.IsRunning,
                    RunningAppId: running != 0 ? running : null),
                AgentJson.Options);
        });

        app.MapGet("/games", () =>
        {
            try
            {
                return Results.Json(services.Games.Games(), AgentJson.Options);
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                // An unreadable library/manifest folder must not take the server down.
                return Error(ex.Message);
            }
        });

        app.MapGet("/games/{appId:int}/icon", (int appId) =>
        {
            // Steam rewrites its icon cache, so lookup and read can both race with it: treat as "no icon".
            try
            {
                if (services.Games.IconPath(appId) is not { } path)
                {
                    return Results.NotFound();
                }
                return Results.File(File.ReadAllBytes(path), SteamIconLocator.ContentType(path));
            }
            catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
            {
                return Results.NotFound();
            }
        });

        app.MapPost("/launch", async (HttpContext context) =>
        {
            var request = await ReadJson<LaunchRequest>(context);
            if (request is null || request.AppId <= 0)
            {
                return Results.BadRequest();
            }
            // Flag first so a fast-starting game can't slip past the watcher; a failed launch expires the flag.
            services.Watcher.LaunchRequested(services.Time.GetUtcNow());
            try
            {
                services.Steam.Launch(request.AppId);
            }
            catch (Exception ex)
            {
                return Results.Problem(ex.Message, statusCode: StatusCodes.Status500InternalServerError);
            }
            return Results.StatusCode(StatusCodes.Status202Accepted);
        });

        app.MapPost("/install", async (HttpContext context) =>
        {
            var request = await ReadJson<InstallRequest>(context);
            if (request is null || request.AppId <= 0)
            {
                return Results.BadRequest();
            }
            try
            {
                services.Steam.Install(request.AppId);
            }
            catch (Exception ex)
            {
                return Results.Problem(ex.Message, statusCode: StatusCodes.Status500InternalServerError);
            }
            return Results.StatusCode(StatusCodes.Status202Accepted);
        });

        app.MapPost("/switch", async (HttpContext context) =>
        {
            var request = await ReadJson<SwitchRequest>(context);
            DeskSide? side = request?.To?.ToLowerInvariant() switch
            {
                "mac" => DeskSide.Mac,
                "pc" => DeskSide.Pc,
                _ => null,
            };
            if (side is null)
            {
                return Results.BadRequest();
            }
            SwitchReport report;
            try
            {
                report = await Task.Run(() => services.Desk.SwitchTo(side.Value));
            }
            catch (Exception ex)
            {
                // SwitchTo reports step failures itself; this covers e.g. the config getter throwing.
                return Error(ex.Message);
            }
            var body = new SwitchResponse(side.Value == DeskSide.Mac ? "mac" : "pc", report.Failures);
            return Results.Json(body, AgentJson.Options,
                statusCode: report.Succeeded ? StatusCodes.Status200OK : StatusCodes.Status500InternalServerError);
        });
    }

    private static IResult Error(string message) =>
        Results.Json(new { error = message }, AgentJson.Options, statusCode: StatusCodes.Status500InternalServerError);

    private static async Task<T?> ReadJson<T>(HttpContext context) where T : class
    {
        try
        {
            return await JsonSerializer.DeserializeAsync<T>(context.Request.Body, AgentJson.Options, context.RequestAborted);
        }
        catch (JsonException)
        {
            return null;
        }
    }
}
