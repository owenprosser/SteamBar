using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.Builder;
using SteamBarAgent.Core.Api;
using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Core.Steam;
using SteamBarAgent.Tests.Desk;

namespace SteamBarAgent.Tests.Api;

public sealed class AgentApiTests : IAsyncLifetime
{
    private const string Token = "test-token";

    private sealed class FakeSteam : ISteamClient
    {
        public bool IsRunning { get; set; } = true;
        public int RunningAppId { get; set; }
        public List<int> Launched { get; } = [];
        public List<int> Installed { get; } = [];
        public Exception? LaunchFailure { get; set; }

        public void Launch(int appId)
        {
            if (LaunchFailure is not null)
            {
                throw LaunchFailure;
            }
            Launched.Add(appId);
        }

        public void Install(int appId)
        {
            if (LaunchFailure is not null)
            {
                throw LaunchFailure;
            }
            Installed.Add(appId);
        }
    }

    private sealed class FakeGames(string? iconPath) : IGameSource
    {
        public Exception? GamesFailure { get; set; }
        public Exception? IconFailure { get; set; }

        public IReadOnlyList<GameInfo> Games() =>
            GamesFailure is not null
                ? throw GamesFailure
                :
                [
                    new GameInfo(1145350, "Hades II", 1763380000, true, 12884901888, true),
                    new GameInfo(228980, "Steamworks Common Redistributables", 0, true),
                ];

        public string? IconPath(int appId) =>
            IconFailure is not null ? throw IconFailure : appId == 1145350 ? iconPath : null;
    }

    private sealed class FakeNetwork : INetworkInfo
    {
        public IPAddress? LastLocalAddress { get; private set; }
        public string HostName => "GAMING-PC";

        public string MacAddressFor(IPAddress? localAddress)
        {
            LastLocalAddress = localAddress;
            return "AA:BB:CC:DD:EE:FF";
        }
    }

    private readonly TempDirectory _dir = new();
    private readonly FakeSteam _steam = new();
    private readonly FakeNetwork _network = new();
    private readonly FakeDisplaySwitcher _display = new();
    private readonly FakeHostSwitcher _hosts = new();
    private readonly GameExitWatcher _watcher = new();
    private FakeGames _games = null!;
    private AgentConfig _config = new() { Token = Token };
    private Func<AgentConfig> _deskConfig = null!;
    private WebApplication _app = null!;
    private HttpClient _client = null!;

    public async Task InitializeAsync()
    {
        _deskConfig = () => _config;
        _games = new FakeGames(_dir.Write("icon.jpg", "JPEGDATA"));
        var services = new AgentServices(
            () => _config, _steam, _games, _network, _watcher,
            new DeskSwitcher(_display, _hosts, () => _deskConfig()), TimeProvider.System);
        _app = AgentApi.Build(services, IPAddress.Loopback, port: 0);
        await _app.StartAsync();
        _client = new HttpClient { BaseAddress = new Uri(_app.Urls.First()) };
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", Token);
    }

    public async Task DisposeAsync()
    {
        _client.Dispose();
        await _app.DisposeAsync();
        _dir.Dispose();
    }

    private static StringContent Json(string json) => new(json, Encoding.UTF8, "application/json");

    [Fact]
    public async Task StatusMatchesMacContract()
    {
        _steam.RunningAppId = 1145350;

        var response = await _client.GetAsync("/status");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("application/json", response.Content.Headers.ContentType?.MediaType);
        Assert.Equal(
            """{"online":true,"hostname":"GAMING-PC","macAddress":"AA:BB:CC:DD:EE:FF","steamRunning":true,"runningAppId":1145350}""",
            await response.Content.ReadAsStringAsync());
        Assert.Equal(IPAddress.Loopback, _network.LastLocalAddress);
    }

    [Fact]
    public async Task StatusOmitsRunningAppIdWhenNoGame()
    {
        _steam.IsRunning = false;

        var body = await _client.GetStringAsync("/status");

        Assert.Equal(
            """{"online":true,"hostname":"GAMING-PC","macAddress":"AA:BB:CC:DD:EE:FF","steamRunning":false}""",
            body);
    }

    [Fact]
    public async Task GamesMatchMacContract()
    {
        var body = await _client.GetStringAsync("/games");

        Assert.Equal(
            """[{"appId":1145350,"name":"Hades II","lastPlayed":1763380000,"installed":true,"sizeOnDisk":12884901888,"updatePending":true},{"appId":228980,"name":"Steamworks Common Redistributables","lastPlayed":0,"installed":true,"updatePending":false}]""",
            body);
    }

    [Fact]
    public async Task GamesEnumerationFailureReturns500Json()
    {
        _games.GamesFailure = new UnauthorizedAccessException("library folder locked");

        var response = await _client.GetAsync("/games");

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.Equal("application/json", response.Content.Headers.ContentType?.MediaType);
        Assert.Equal("""{"error":"library folder locked"}""", await response.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.OK, (await _client.GetAsync("/status")).StatusCode); // server still alive
    }

    [Fact]
    public async Task IconReturnsBytesOr404()
    {
        var response = await _client.GetAsync("/games/1145350/icon");
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("image/jpeg", response.Content.Headers.ContentType?.MediaType);
        Assert.Equal("JPEGDATA", await response.Content.ReadAsStringAsync());

        Assert.Equal(HttpStatusCode.NotFound, (await _client.GetAsync("/games/570/icon")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await _client.GetAsync("/games/abc/icon")).StatusCode);
    }

    [Theory]
    [InlineData(typeof(IOException))]
    [InlineData(typeof(UnauthorizedAccessException))]
    public async Task IconLookupFailureIs404(Type failure)
    {
        _games.IconFailure = (Exception)Activator.CreateInstance(failure)!;

        Assert.Equal(HttpStatusCode.NotFound, (await _client.GetAsync("/games/1145350/icon")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await _client.GetAsync("/status")).StatusCode);
    }

    [Fact]
    public async Task IconFileVanishedBeforeReadIs404()
    {
        File.Delete(_dir.Combine("icon.jpg"));

        Assert.Equal(HttpStatusCode.NotFound, (await _client.GetAsync("/games/1145350/icon")).StatusCode);
    }

    [Fact]
    public async Task LaunchReturns202AndSetsTheFlag()
    {
        var response = await _client.PostAsync("/launch", Json("""{"appId":1145350}"""));

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        Assert.Equal([1145350], _steam.Launched);
        Assert.True(_watcher.LaunchedFromMac);
    }

    [Theory]
    [InlineData("""{"appId":0}""")]
    [InlineData("""{"appId":"x"}""")]
    [InlineData("""not json""")]
    [InlineData("""{}""")]
    public async Task LaunchRejectsBadBodies(string body)
    {
        var response = await _client.PostAsync("/launch", Json(body));

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Empty(_steam.Launched);
        Assert.False(_watcher.LaunchedFromMac);
    }

    [Fact]
    public async Task LaunchFailureReturns500()
    {
        _steam.LaunchFailure = new InvalidOperationException("No application is associated with steam://");

        var response = await _client.PostAsync("/launch", Json("""{"appId":570}"""));

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.Contains("No application is associated", await response.Content.ReadAsStringAsync());
    }

    [Fact]
    public async Task InstallReturns202WithoutSettingTheFlag()
    {
        var response = await _client.PostAsync("/install", Json("""{"appId":1086940}"""));

        Assert.Equal(HttpStatusCode.Accepted, response.StatusCode);
        Assert.Equal([1086940], _steam.Installed);
        Assert.Empty(_steam.Launched);
        Assert.False(_watcher.LaunchedFromMac);
    }

    [Theory]
    [InlineData("""{"appId":0}""")]
    [InlineData("""{}""")]
    [InlineData("not json")]
    public async Task InstallRejectsBadBodies(string body)
    {
        var response = await _client.PostAsync("/install", Json(body));

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Empty(_steam.Installed);
    }

    [Fact]
    public async Task InstallFailureReturns500()
    {
        _steam.LaunchFailure = new InvalidOperationException("No application is associated with steam://");

        var response = await _client.PostAsync("/install", Json("""{"appId":570}"""));

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
    }

    [Fact]
    public async Task InstallNeedsTheToken()
    {
        _client.DefaultRequestHeaders.Authorization = null;

        var response = await _client.PostAsync("/install", Json("""{"appId":570}"""));

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.Empty(_steam.Installed);
    }

    [Fact]
    public async Task SwitchToMacRunsDisplayAndDevices()
    {
        var response = await _client.PostAsync("/switch", Json("""{"to":"mac"}"""));

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("""{"switched":"mac","failures":[]}""", await response.Content.ReadAsStringAsync());
        Assert.Equal([0x0F], _display.Inputs);
        Assert.Equal([(0xB35B, 1)], _hosts.Calls);
    }

    [Fact]
    public async Task SwitchToPcWithFailureReturns500ListingIt()
    {
        _hosts.Failing.Add(0xB35B);

        var response = await _client.PostAsync("/switch", Json("""{"to":"PC"}"""));

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        var body = await response.Content.ReadFromJsonAsync<SwitchResponse>(AgentJson.Options);
        Assert.Equal("pc", body!.Switched);
        Assert.Equal(["MX Keys (channel 2): No reply to HID++ getFeature(0x1814)"], body.Failures);
        Assert.Equal([0x11], _display.Inputs);
    }

    [Fact]
    public async Task SwitchWhenConfigThrowsReturns500Json()
    {
        _deskConfig = () => throw new IOException("config unreadable");

        var response = await _client.PostAsync("/switch", Json("""{"to":"mac"}"""));

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.Equal("""{"error":"config unreadable"}""", await response.Content.ReadAsStringAsync());
        Assert.Equal(HttpStatusCode.OK, (await _client.GetAsync("/status")).StatusCode);
    }

    [Theory]
    [InlineData("""{"to":"tv"}""")]
    [InlineData("""{}""")]
    public async Task SwitchRejectsUnknownSide(string body)
    {
        Assert.Equal(HttpStatusCode.BadRequest, (await _client.PostAsync("/switch", Json(body))).StatusCode);
        Assert.Empty(_display.Inputs);
    }

    [Theory]
    [InlineData("/status")]
    [InlineData("/games")]
    [InlineData("/games/1145350/icon")]
    [InlineData("/nope")]
    public async Task WrongOrMissingTokenIs401(string path)
    {
        using var wrong = new HttpRequestMessage(HttpMethod.Get, path);
        wrong.Headers.Authorization = new AuthenticationHeaderValue("Bearer", "nope");
        using var missing = new HttpRequestMessage(HttpMethod.Get, path);
        missing.Headers.Authorization = null;
        _client.DefaultRequestHeaders.Authorization = null;

        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.SendAsync(wrong)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.SendAsync(missing)).StatusCode);
    }

    [Fact]
    public async Task UnsetTokenRejectsEverything()
    {
        _config = _config with { Token = "" };
        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "");

        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetAsync("/status")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.PostAsync("/launch", Json("""{"appId":570}"""))).StatusCode);
        Assert.Empty(_steam.Launched);
    }

    [Fact]
    public async Task TokenChangesApplyWithoutRestart()
    {
        _config = _config with { Token = "rotated" };

        Assert.Equal(HttpStatusCode.Unauthorized, (await _client.GetAsync("/status")).StatusCode);

        _client.DefaultRequestHeaders.Authorization = new AuthenticationHeaderValue("Bearer", "rotated");
        Assert.Equal(HttpStatusCode.OK, (await _client.GetAsync("/status")).StatusCode);
    }
}
