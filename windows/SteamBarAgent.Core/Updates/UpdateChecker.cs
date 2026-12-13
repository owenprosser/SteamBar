using System.Net;
using System.Net.Http.Headers;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace SteamBarAgent.Core.Updates;

/// <summary>A newer agent release on GitHub, with the URLs of its installer and checksum file.</summary>
public sealed record AvailableUpdate(Version Version, string TagName, Uri InstallerUrl, Uri ChecksumsUrl, Uri ReleasePage)
{
    public string InstallerName => ReleaseAssets.InstallerName(Version);
}

/// <summary>Something went wrong checking for or downloading an update; the message is shown to the user.</summary>
public sealed class UpdateException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>Names shared with the release workflow (<c>.github/workflows/agent-release.yml</c>).</summary>
public static class ReleaseAssets
{
    public const string Repository = "owenprosser/SteamBar";
    public const string TagPrefix = "agent-v";
    public const string ChecksumsName = "SHA256SUMS.txt";

    public static string InstallerName(Version version) => $"SteamBarAgentSetup-{version.ToString(3)}.exe";

    /// <summary>The version in a tag like <c>agent-v1.2.3</c>, or null for other tags (such as Mac releases).</summary>
    public static Version? VersionFromTag(string tag)
    {
        if (!tag.StartsWith(TagPrefix, StringComparison.Ordinal)
            || !Version.TryParse(tag[TagPrefix.Length..], out var version)
            || version.Build < 0 || version.Revision >= 0)
        {
            return null;
        }
        return version;
    }

    /// <summary>Major.minor.build, so an assembly version (1.2.3.0) compares equal to its tag (1.2.3).</summary>
    public static Version Normalize(Version version) => new(version.Major, version.Minor, Math.Max(version.Build, 0));
}

/// <summary>Asks the GitHub Releases API for the newest agent release.</summary>
public sealed class UpdateChecker(HttpClient http, string repository = ReleaseAssets.Repository)
{
    /// <summary>The newest published agent release if it is newer than <paramref name="current"/>, else null.</summary>
    /// <exception cref="UpdateException">GitHub couldn't be reached or answered with an error.</exception>
    public async Task<AvailableUpdate?> CheckAsync(Version current, CancellationToken cancellationToken = default)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, $"https://api.github.com/repos/{repository}/releases?per_page=30");
        request.Headers.UserAgent.Add(new ProductInfoHeaderValue("SteamBarAgent", ReleaseAssets.Normalize(current).ToString(3)));
        request.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/vnd.github+json"));
        request.Headers.Add("X-GitHub-Api-Version", "2022-11-28");

        List<Release>? releases;
        try
        {
            using var response = await http.SendAsync(request, cancellationToken);
            if (response.StatusCode == HttpStatusCode.NotFound)
            {
                // Also what an anonymous request to a private repository gets.
                throw new UpdateException("No releases were found on GitHub (the repository may be private).");
            }
            if (!response.IsSuccessStatusCode)
            {
                throw new UpdateException($"GitHub answered {(int)response.StatusCode} {response.ReasonPhrase}.");
            }
            await using var body = await response.Content.ReadAsStreamAsync(cancellationToken);
            releases = await JsonSerializer.DeserializeAsync<List<Release>>(body, cancellationToken: cancellationToken);
        }
        catch (HttpRequestException ex)
        {
            throw new UpdateException($"Couldn't reach GitHub: {ex.Message}", ex);
        }
        catch (TaskCanceledException ex) when (!cancellationToken.IsCancellationRequested)
        {
            throw new UpdateException("GitHub didn't answer in time.", ex);
        }
        catch (JsonException ex)
        {
            throw new UpdateException("GitHub's answer wasn't understood.", ex);
        }

        var newest = (releases ?? [])
            .Where(r => !r.Draft && !r.Prerelease)
            .Select(ToUpdate)
            .OfType<AvailableUpdate>()
            .MaxBy(u => u.Version);
        return newest is not null && newest.Version > ReleaseAssets.Normalize(current) ? newest : null;
    }

    /// <summary>An agent release that has both the installer and the checksum file, else null.</summary>
    private static AvailableUpdate? ToUpdate(Release release)
    {
        if (release.TagName is null || ReleaseAssets.VersionFromTag(release.TagName) is not { } version)
        {
            return null;
        }
        var assets = release.Assets ?? [];
        var installer = assets.FirstOrDefault(a => a.Name == ReleaseAssets.InstallerName(version));
        var checksums = assets.FirstOrDefault(a => a.Name == ReleaseAssets.ChecksumsName);
        if (installer?.DownloadUrl is null || checksums?.DownloadUrl is null || release.HtmlUrl is null)
        {
            return null;
        }
        return new AvailableUpdate(version, release.TagName, installer.DownloadUrl, checksums.DownloadUrl, release.HtmlUrl);
    }

    private sealed record Release(
        [property: JsonPropertyName("tag_name")] string? TagName,
        [property: JsonPropertyName("draft")] bool Draft,
        [property: JsonPropertyName("prerelease")] bool Prerelease,
        [property: JsonPropertyName("html_url")] Uri? HtmlUrl,
        [property: JsonPropertyName("assets")] List<Asset>? Assets);

    private sealed record Asset(
        [property: JsonPropertyName("name")] string? Name,
        [property: JsonPropertyName("browser_download_url")] Uri? DownloadUrl);
}
