using System.Net.Http.Headers;
using System.Security.Cryptography;

namespace SteamBarAgent.Core.Updates;

/// <summary>Downloads a release's installer and checks it against the release's <c>SHA256SUMS.txt</c>.</summary>
public sealed class UpdateDownloader(HttpClient http)
{
    /// <summary>Downloads the installer into <paramref name="directory"/> and returns its path.</summary>
    /// <exception cref="UpdateException">The download failed or the file didn't match its checksum.</exception>
    public async Task<string> DownloadAsync(AvailableUpdate update, string directory, CancellationToken cancellationToken = default)
    {
        Directory.CreateDirectory(directory);
        var path = Path.Combine(directory, update.InstallerName);
        var partial = path + ".partial";
        try
        {
            var sums = await GetStringAsync(update.ChecksumsUrl, cancellationToken);
            var expected = FindChecksum(sums, update.InstallerName)
                ?? throw new UpdateException($"The release's {ReleaseAssets.ChecksumsName} has no entry for {update.InstallerName}.");

            using (var request = NewRequest(update.InstallerUrl))
            using (var response = await http.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cancellationToken))
            {
                EnsureSuccess(response);
                await using var body = await response.Content.ReadAsStreamAsync(cancellationToken);
                await using var file = File.Create(partial);
                await body.CopyToAsync(file, cancellationToken);
            }

            string actual;
            await using (var file = File.OpenRead(partial))
            {
                actual = Convert.ToHexStringLower(await SHA256.HashDataAsync(file, cancellationToken));
            }
            if (!string.Equals(actual, expected, StringComparison.OrdinalIgnoreCase))
            {
                throw new UpdateException("The downloaded installer didn't match its checksum, so it wasn't run.");
            }
            File.Move(partial, path, overwrite: true);
            return path;
        }
        catch (HttpRequestException ex)
        {
            throw new UpdateException($"Download failed: {ex.Message}", ex);
        }
        catch (TaskCanceledException ex) when (!cancellationToken.IsCancellationRequested)
        {
            throw new UpdateException("The download timed out.", ex);
        }
        finally
        {
            TryDelete(partial);
        }
    }

    /// <summary>
    /// The SHA-256 for <paramref name="fileName"/> in <c>sha256sum</c> format (<c>&lt;hex&gt;  &lt;name&gt;</c>,
    /// optionally <c>*&lt;name&gt;</c>), or null.
    /// </summary>
    public static string? FindChecksum(string sums, string fileName)
    {
        foreach (var line in sums.Split('\n'))
        {
            var parts = line.Trim().Split((char[]?)null, 2, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length == 2 && parts[1].TrimStart('*') == fileName
                && parts[0].Length == 64 && parts[0].All(Uri.IsHexDigit))
            {
                return parts[0].ToLowerInvariant();
            }
        }
        return null;
    }

    private async Task<string> GetStringAsync(Uri url, CancellationToken cancellationToken)
    {
        using var request = NewRequest(url);
        using var response = await http.SendAsync(request, cancellationToken);
        EnsureSuccess(response);
        return await response.Content.ReadAsStringAsync(cancellationToken);
    }

    private static HttpRequestMessage NewRequest(Uri url)
    {
        var request = new HttpRequestMessage(HttpMethod.Get, url);
        request.Headers.UserAgent.Add(new ProductInfoHeaderValue("SteamBarAgent", "1"));
        return request;
    }

    private static void EnsureSuccess(HttpResponseMessage response)
    {
        if (!response.IsSuccessStatusCode)
        {
            throw new UpdateException($"Download failed: {(int)response.StatusCode} {response.ReasonPhrase}.");
        }
    }

    private static void TryDelete(string path)
    {
        try
        {
            File.Delete(path);
        }
        catch (IOException)
        {
        }
        catch (UnauthorizedAccessException)
        {
        }
    }
}
