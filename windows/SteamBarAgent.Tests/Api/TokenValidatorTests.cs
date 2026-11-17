using SteamBarAgent.Core.Api;

namespace SteamBarAgent.Tests.Api;

public class TokenValidatorTests
{
    private const string Token = "q3J9l0c2rXJ0b2tlbi1mb3ItdGVzdHMtb25seS0xMjM";

    [Fact]
    public void AcceptsMatchingBearerToken()
    {
        Assert.True(TokenValidator.IsAuthorized(Token, $"Bearer {Token}"));
    }

    [Fact]
    public void SchemeIsCaseInsensitiveAndWhitespaceIsTrimmed()
    {
        Assert.True(TokenValidator.IsAuthorized($" {Token}\n", $"bearer  {Token} "));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("   ")]
    public void RejectsEverythingWhenNoTokenConfigured(string? configured)
    {
        Assert.False(TokenValidator.IsAuthorized(configured, "Bearer "));
        Assert.False(TokenValidator.IsAuthorized(configured, $"Bearer {Token}"));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("Bearer")]
    [InlineData("Bearer wrong")]
    [InlineData("Basic q3J9l0c2rXJ0b2tlbi1mb3ItdGVzdHMtb25seS0xMjM")]
    [InlineData("q3J9l0c2rXJ0b2tlbi1mb3ItdGVzdHMtb25seS0xMjM")]
    [InlineData("Bearer q3J9l0c2rXJ0b2tlbi1mb3ItdGVzdHMtb25seS0xMjMx")]
    public void RejectsMissingOrWrongToken(string? header)
    {
        Assert.False(TokenValidator.IsAuthorized(Token, header));
    }
}
