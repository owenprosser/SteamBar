using System.Security.Cryptography;
using System.Text;

namespace SteamBarAgent.Core.Api;

/// <summary>Checks the <c>Authorization: Bearer &lt;token&gt;</c> header against the configured token.</summary>
public static class TokenValidator
{
    private const string Scheme = "Bearer ";

    /// <summary>
    /// True only when a token is configured and the header carries exactly that token.
    /// Compares SHA-256 digests in constant time, so neither content nor length leaks through timing.
    /// </summary>
    public static bool IsAuthorized(string? configuredToken, string? authorizationHeader)
    {
        var expected = configuredToken?.Trim();
        if (string.IsNullOrEmpty(expected) || authorizationHeader is null)
        {
            return false;
        }
        if (!authorizationHeader.StartsWith(Scheme, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }
        var presented = authorizationHeader[Scheme.Length..].Trim();
        return CryptographicOperations.FixedTimeEquals(Digest(expected), Digest(presented));
    }

    private static byte[] Digest(string value) => SHA256.HashData(Encoding.UTF8.GetBytes(value));
}
