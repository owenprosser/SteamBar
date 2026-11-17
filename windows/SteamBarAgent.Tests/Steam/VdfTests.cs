using SteamBarAgent.Core.Steam;

namespace SteamBarAgent.Tests.Steam;

public class VdfTests
{
    [Fact]
    public void ParsesNestedObjectsAndValues()
    {
        var root = Vdf.Parse("""
            "AppState"
            {
                "appid"     "1145350"
                "name"      "Hades II"
                "UserConfig"
                {
                    "language"  "english"
                }
            }
            """);

        var app = root["AppState"]!;
        Assert.True(app.IsObject);
        Assert.Equal("1145350", app["appid"]!.Value);
        Assert.Equal("Hades II", app["name"]!.Value);
        Assert.Equal("english", app.Path("UserConfig", "language")!.Value);
        Assert.Equal(1145350L, app.GetLong("appid"));
    }

    [Fact]
    public void KeysAreCaseInsensitiveAndKeepDocumentOrder()
    {
        var root = Vdf.Parse("""
            "Root" { "b" "2" "A" "1" "c" { } }
            """);

        var node = root["root"]!;
        Assert.Equal("1", node["a"]!.Value);
        Assert.Equal(["b", "A", "c"], node.Children.Select(c => c.Key));
        Assert.True(node["c"]!.IsObject);
        Assert.Empty(node["c"]!.Children);
    }

    [Fact]
    public void UnescapesBackslashesQuotesAndControlCharacters()
    {
        var root = Vdf.Parse("""
            "k" { "path" "C:\\Program Files (x86)\\Steam" "json" "{\"a\":1}" "lines" "one\ntwo\tthree" }
            """);

        Assert.Equal(@"C:\Program Files (x86)\Steam", root.Path("k", "path")!.Value);
        Assert.Equal("{\"a\":1}", root.Path("k", "json")!.Value);
        Assert.Equal("one\ntwo\tthree", root.Path("k", "lines")!.Value);
    }

    [Fact]
    public void SkipsCommentsConditionalsAndAcceptsBareTokens()
    {
        var root = Vdf.Parse("""
            // leading comment
            Root
            {
                key value // trailing comment
                "win" "1" [$WIN32]
                "empty" ""
            }
            """);

        Assert.Equal("value", root.Path("Root", "key")!.Value);
        Assert.Equal("1", root.Path("Root", "win")!.Value);
        Assert.Equal("", root.Path("Root", "empty")!.Value);
    }

    [Fact]
    public void MissingKeysReturnNull()
    {
        var root = Vdf.Parse("\"a\" { \"b\" \"1\" }");

        Assert.Null(root["missing"]);
        Assert.Null(root.Path("a", "b", "c"));
        Assert.Null(root["a"]!.GetLong("missing"));
        Assert.Null(Vdf.Parse("\"a\" { \"b\" \"x\" }")["a"]!.GetLong("b"));
    }

    [Theory]
    [InlineData("\"a\" { \"b\" \"1\"")]
    [InlineData("\"a\" \"1\" }")]
    [InlineData("\"a\" { \"b\" }")]
    [InlineData("\"a\"")]
    [InlineData("\"a\" \"unterminated")]
    [InlineData("{ \"a\" \"1\" }")]
    public void MalformedDocumentsThrowFormatException(string text)
    {
        Assert.Throws<FormatException>(() => Vdf.Parse(text));
    }

    [Fact]
    public void ParsesRealLocalConfigFixture()
    {
        var root = Vdf.ParseFile(Fixtures.PathOf("localconfig.vdf"));

        var apps = root.Path("UserLocalConfigStore", "Software", "Valve", "Steam", "apps")!;
        Assert.Equal(1763380000L, apps["1145350"]!.GetLong("LastPlayed"));
        Assert.Equal("{\"content_descriptors\":[]}", root.Path("UserLocalConfigStore", "friends", "communitypreferences")!.Value);
    }
}
