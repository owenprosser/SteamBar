using System.Net;
using System.Security.Cryptography;
using System.Text;
using SteamBarAgent.Core.Updates;

namespace SteamBarAgent.Tests.Updates;

/// <summary>Answers requests from a URL → response table and records what was asked for.</summary>
internal sealed class StubHandler : HttpMessageHandler
{
    public Dictionary<string, Func<HttpResponseMessage>> Routes { get; } = [];
    public List<HttpRequestMessage> Requests { get; } = [];

    public void Add(string url, string body, HttpStatusCode status = HttpStatusCode.OK) =>
        Routes[url] = () => new HttpResponseMessage(status) { Content = new StringContent(body) };

    public void Add(string url, byte[] body) =>
        Routes[url] = () => new HttpResponseMessage(HttpStatusCode.OK) { Content = new ByteArrayContent(body) };

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        Requests.Add(request);
        return Task.FromResult(Routes.TryGetValue(request.RequestUri!.ToString(), out var respond)
            ? respond()
            : new HttpResponseMessage(HttpStatusCode.NotFound));
    }
}

public sealed class ReleaseAssetsTests
{
    [Theory]
    [InlineData("agent-v1.2.3", "1.2.3")]
    [InlineData("agent-v10.0.0", "10.0.0")]
    public void ParsesAgentTags(string tag, string expected) =>
        Assert.Equal(Version.Parse(expected), ReleaseAssets.VersionFromTag(tag));

    [Theory]
    [InlineData("mac-v1.2.3")]
    [InlineData("v1.2.3")]
    [InlineData("agent-v1.2")]
    [InlineData("agent-v1.2.3.4")]
    [InlineData("agent-v1.2.3-beta")]
    public void IgnoresOtherTags(string tag) => Assert.Null(ReleaseAssets.VersionFromTag(tag));

    [Fact]
    public void NormalizesAssemblyVersions() =>
        Assert.Equal(new Version(1, 2, 3), ReleaseAssets.Normalize(new Version(1, 2, 3, 0)));

    [Fact]
    public void InstallerNameUsesThreePartVersion() =>
        Assert.Equal("SteamBarAgentSetup-1.2.3.exe", ReleaseAssets.InstallerName(new Version(1, 2, 3)));
}

public sealed class UpdateCheckerTests
{
    private const string ReleasesUrl = "https://api.github.com/repos/owner/repo/releases?per_page=30";

    private static string Release(string tag, bool draft = false, bool prerelease = false, bool withInstaller = true)
    {
        var version = tag.StartsWith("agent-v") ? tag["agent-v".Length..] : "0";
        var installer = withInstaller
            ? $$"""{ "name": "SteamBarAgentSetup-{{version}}.exe", "browser_download_url": "https://dl/{{tag}}/setup.exe" },"""
            : "";
        return $$"""
            {
              "tag_name": "{{tag}}", "draft": {{(draft ? "true" : "false")}}, "prerelease": {{(prerelease ? "true" : "false")}},
              "html_url": "https://github.com/owner/repo/releases/tag/{{tag}}",
              "assets": [
                {{installer}}
                { "name": "SHA256SUMS.txt", "browser_download_url": "https://dl/{{tag}}/sums.txt" }
              ]
            }
            """;
    }

    private static (UpdateChecker, StubHandler) Checker(params string[] releases)
    {
        var handler = new StubHandler();
        handler.Add(ReleasesUrl, $"[{string.Join(',', releases)}]");
        return (new UpdateChecker(new HttpClient(handler), "owner/repo"), handler);
    }

    [Fact]
    public async Task FindsTheNewestAgentRelease()
    {
        var (checker, _) = Checker(Release("agent-v1.1.0"), Release("agent-v1.3.0"), Release("agent-v1.2.0"));

        var update = await checker.CheckAsync(new Version(1, 0, 0, 0));

        Assert.NotNull(update);
        Assert.Equal(new Version(1, 3, 0), update.Version);
        Assert.Equal("agent-v1.3.0", update.TagName);
        Assert.Equal(new Uri("https://dl/agent-v1.3.0/setup.exe"), update.InstallerUrl);
        Assert.Equal(new Uri("https://dl/agent-v1.3.0/sums.txt"), update.ChecksumsUrl);
        Assert.Equal(new Uri("https://github.com/owner/repo/releases/tag/agent-v1.3.0"), update.ReleasePage);
    }

    [Fact]
    public async Task NothingWhenAlreadyCurrentOrNewer()
    {
        var (checker, _) = Checker(Release("agent-v1.2.0"));

        Assert.Null(await checker.CheckAsync(new Version(1, 2, 0, 0)));
        Assert.Null(await checker.CheckAsync(new Version(1, 3, 0)));
    }

    [Fact]
    public async Task SkipsDraftsPrereleasesOtherTagsAndReleasesWithoutAnInstaller()
    {
        var (checker, _) = Checker(
            Release("agent-v2.0.0", draft: true),
            Release("agent-v1.9.0", prerelease: true),
            Release("mac-v5.0.0"),
            Release("agent-v1.8.0", withInstaller: false),
            Release("agent-v1.1.0"));

        var update = await checker.CheckAsync(new Version(1, 0, 0));

        Assert.Equal(new Version(1, 1, 0), update?.Version);
    }

    [Fact]
    public async Task SendsTheHeadersGitHubRequires()
    {
        var (checker, handler) = Checker();

        await checker.CheckAsync(new Version(1, 2, 3, 0));

        var request = Assert.Single(handler.Requests);
        Assert.Equal("SteamBarAgent/1.2.3", request.Headers.UserAgent.ToString());
        Assert.Contains(request.Headers.Accept, a => a.MediaType == "application/vnd.github+json");
    }

    [Fact]
    public async Task NotFoundMentionsAPrivateRepository()
    {
        var checker = new UpdateChecker(new HttpClient(new StubHandler()), "owner/repo");

        var error = await Assert.ThrowsAsync<UpdateException>(() => checker.CheckAsync(new Version(1, 0, 0)));

        Assert.Contains("private", error.Message);
    }

    [Fact]
    public async Task ServerErrorsAndBadJsonBecomeUpdateExceptions()
    {
        var handler = new StubHandler();
        handler.Add(ReleasesUrl, "nope", HttpStatusCode.Forbidden);
        var checker = new UpdateChecker(new HttpClient(handler), "owner/repo");
        await Assert.ThrowsAsync<UpdateException>(() => checker.CheckAsync(new Version(1, 0, 0)));

        handler.Add(ReleasesUrl, "{not json");
        await Assert.ThrowsAsync<UpdateException>(() => checker.CheckAsync(new Version(1, 0, 0)));
    }
}

public sealed class UpdateDownloaderTests
{
    private static readonly byte[] Installer = Encoding.UTF8.GetBytes("pretend installer");
    private static readonly string InstallerHash = Convert.ToHexStringLower(SHA256.HashData(Installer));

    private static readonly AvailableUpdate Update = new(
        new Version(1, 2, 0), "agent-v1.2.0",
        new Uri("https://dl/setup.exe"), new Uri("https://dl/sums.txt"), new Uri("https://github.com/r"));

    private static StubHandler Handler(string sums)
    {
        var handler = new StubHandler();
        handler.Add("https://dl/sums.txt", sums);
        handler.Add("https://dl/setup.exe", Installer);
        return handler;
    }

    [Fact]
    public async Task DownloadsAndVerifiesTheInstaller()
    {
        using var temp = new TempDirectory();
        var handler = Handler($"{InstallerHash.ToUpperInvariant()}  SteamBarAgentSetup-1.2.0.exe\r\nabc  other.zip\r\n");

        var path = await new UpdateDownloader(new HttpClient(handler)).DownloadAsync(Update, temp.Path);

        Assert.Equal(temp.Combine("SteamBarAgentSetup-1.2.0.exe"), path);
        Assert.Equal(Installer, await File.ReadAllBytesAsync(path));
        Assert.Single(Directory.GetFiles(temp.Path));
    }

    [Fact]
    public async Task RejectsAMismatchedChecksumAndLeavesNothingBehind()
    {
        using var temp = new TempDirectory();
        var handler = Handler($"{new string('0', 64)}  SteamBarAgentSetup-1.2.0.exe\n");

        var error = await Assert.ThrowsAsync<UpdateException>(
            () => new UpdateDownloader(new HttpClient(handler)).DownloadAsync(Update, temp.Path));

        Assert.Contains("checksum", error.Message);
        Assert.Empty(Directory.GetFiles(temp.Path));
    }

    [Fact]
    public async Task RejectsAChecksumFileWithoutTheInstaller()
    {
        using var temp = new TempDirectory();
        var handler = Handler($"{InstallerHash}  SteamBarAgent-1.2.0-portable.zip\n");

        await Assert.ThrowsAsync<UpdateException>(
            () => new UpdateDownloader(new HttpClient(handler)).DownloadAsync(Update, temp.Path));
        Assert.Empty(Directory.GetFiles(temp.Path));
    }

    [Fact]
    public async Task FailedDownloadsBecomeUpdateExceptions()
    {
        using var temp = new TempDirectory();
        var handler = new StubHandler();

        await Assert.ThrowsAsync<UpdateException>(
            () => new UpdateDownloader(new HttpClient(handler)).DownloadAsync(Update, temp.Path));
    }

    [Theory]
    [InlineData("HASH  SteamBarAgentSetup-1.2.0.exe", true)]
    [InlineData("HASH *SteamBarAgentSetup-1.2.0.exe", true)]
    [InlineData("HASH  SteamBarAgentSetup-1.2.0.exe.bak", false)]
    [InlineData("short  SteamBarAgentSetup-1.2.0.exe", false)]
    public void FindsChecksumsInSha256SumFormat(string line, bool found)
    {
        var sums = line.Replace("HASH", InstallerHash);

        Assert.Equal(found ? InstallerHash : null, UpdateDownloader.FindChecksum(sums, "SteamBarAgentSetup-1.2.0.exe"));
    }
}
