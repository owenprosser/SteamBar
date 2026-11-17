namespace SteamBarAgent.Core.Steam;

/// <summary>Finds a game's small icon in Steam's library cache (<c>Steam/appcache/librarycache</c>).</summary>
public static class SteamIconLocator
{
    /// <summary>
    /// Old flat layout: <c>librarycache/&lt;appid&gt;_icon.jpg</c>.
    /// Current layout: <c>librarycache/&lt;appid&gt;/&lt;40-hex-digit hash&gt;.jpg</c> (the community icon, named
    /// after the Web API's img_icon_url) next to header.jpg, library_600x900.jpg, logo.png and so on.
    /// Returns null when neither exists; artwork such as header.jpg is never used as an icon.
    /// </summary>
    public static string? Find(string steamPath, int appId)
    {
        var cache = Path.Combine(steamPath, "appcache", "librarycache");
        var flat = Path.Combine(cache, $"{appId}_icon.jpg");
        if (File.Exists(flat))
        {
            return flat;
        }
        var folder = Path.Combine(cache, appId.ToString(System.Globalization.CultureInfo.InvariantCulture));
        if (!Directory.Exists(folder))
        {
            return null;
        }
        return Directory.EnumerateFiles(folder, "*.jpg")
            .Where(file => IsHash(Path.GetFileNameWithoutExtension(file)))
            .Order(StringComparer.Ordinal)
            .FirstOrDefault();
    }

    /// <summary>MIME type for an icon file returned by <see cref="Find"/>.</summary>
    public static string ContentType(string path) => Path.GetExtension(path).ToLowerInvariant() switch
    {
        ".png" => "image/png",
        ".ico" => "image/x-icon",
        _ => "image/jpeg",
    };

    private static bool IsHash(string name) => name.Length == 40 && name.All(char.IsAsciiHexDigit);
}
