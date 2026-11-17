using SteamBarAgent.Core.Config;

namespace SteamBarAgent.Tests.Config;

public class ConfigStoreTests
{
    [Fact]
    public void FirstLoadWritesAndReturnsDefaults()
    {
        using var dir = new TempDirectory();
        var store = new ConfigStore(dir.Combine("SteamBarAgent", "config.json"));

        var config = store.Load();

        Assert.True(File.Exists(store.Path));
        Assert.Equal("", config.Token);
        Assert.False(config.HasToken);
        Assert.Equal(47830, config.Port);
        Assert.Equal(0x0F, config.MacInput);
        Assert.Equal(0x11, config.PcInput);
        Assert.Equal(
            [
                new DeviceConfig { Name = "MX Keys", ProductId = 0xB35B, MacChannel = 1, PcChannel = 2, Enabled = true },
                new DeviceConfig { Name = "MX Master 3S", ProductId = 0xB034, MacChannel = 1, PcChannel = 2, Enabled = false },
            ],
            config.Devices);
    }

    [Fact]
    public void DefaultsAreWrittenWithHexCodesAndCamelCaseKeys()
    {
        using var dir = new TempDirectory();
        var store = new ConfigStore(dir.Combine("config.json"));

        store.Load();
        var json = File.ReadAllText(store.Path);

        Assert.Contains("\"token\": \"\"", json);
        Assert.Contains("\"port\": 47830", json);
        Assert.Contains("\"macInput\": \"0x0F\"", json);
        Assert.Contains("\"pcInput\": \"0x11\"", json);
        Assert.Contains("\"productId\": \"0xB35B\"", json);
        Assert.Contains("\"macChannel\": 1", json);
        Assert.Contains("\"enabled\": true", json);
    }

    [Fact]
    public void ReadsHandEditedFileWithCommentsNumbersAndHexStrings()
    {
        using var dir = new TempDirectory();
        var path = dir.Write("config.json", """
            {
              // pasted from the Mac
              "token": "  abc123  ",
              "port": 50000,
              "macInput": 16,
              "pcInput": "0x12",
              "devices": [
                { "name": "Keys", "productId": "0xb35b", "macChannel": 2, "pcChannel": 3, "enabled": true },
              ],
            }
            """);

        var config = new ConfigStore(path).Load();

        Assert.Equal("abc123", config.Token);
        Assert.True(config.HasToken);
        Assert.Equal(50000, config.Port);
        Assert.Equal(0x10, config.MacInput);
        Assert.Equal(0x12, config.PcInput);
        Assert.Equal(
            [new DeviceConfig { Name = "Keys", ProductId = 0xB35B, MacChannel = 2, PcChannel = 3, Enabled = true }],
            config.Devices);
    }

    [Fact]
    public void MissingKeysKeepDefaults()
    {
        using var dir = new TempDirectory();
        var path = dir.Write("config.json", """{ "token": "t" }""");

        var config = new ConfigStore(path).Load();

        Assert.Equal(47830, config.Port);
        Assert.Equal(AgentConfig.DefaultDevices, config.Devices);
    }

    [Fact]
    public void SaveThenLoadRoundTrips()
    {
        using var dir = new TempDirectory();
        var store = new ConfigStore(dir.Combine("config.json"));
        var config = new AgentConfig
        {
            Token = "tok",
            Port = 1234,
            MacInput = 0x1B,
            PcInput = 0x0111,
            Devices = [new DeviceConfig { Name = "Mouse", ProductId = 0xB034, MacChannel = 3, PcChannel = 1, Enabled = true }],
        };

        store.Save(config);
        var loaded = store.Load();

        Assert.Equal(config.Token, loaded.Token);
        Assert.Equal(config.Port, loaded.Port);
        Assert.Equal(config.MacInput, loaded.MacInput);
        Assert.Equal(config.PcInput, loaded.PcInput);
        Assert.Equal(config.Devices, loaded.Devices);
    }

    [Theory]
    [InlineData("""{ "port": 0 }""", "port 0 must be 1–65535")]
    [InlineData("""{ "devices": [ { "name": "Keys", "productId": 1, "macChannel": 4, "pcChannel": 2 } ] }""", "Keys: macChannel must be 1–3")]
    [InlineData("""{ "pcInput": "0xZZ" }""", "Couldn't read")]
    [InlineData("""not json""", "Couldn't read")]
    [InlineData("""{ "macInput": 15.5 }""", "Couldn't read")]
    [InlineData("""{ "macInput": 99999999999 }""", "Couldn't read")]
    [InlineData("""{ "devices": [ null ] }""", "devices[0]: device entry is null")]
    public void InvalidFilesThrowConfigExceptionNamingTheProblem(string json, string expected)
    {
        using var dir = new TempDirectory();
        var path = dir.Write("config.json", json);

        var error = Assert.Throws<ConfigException>(() => new ConfigStore(path).Load());

        Assert.Contains(expected, error.Message);
    }

    [Fact]
    public void SaveLeavesNoTempFileBehind()
    {
        using var dir = new TempDirectory();
        var store = new ConfigStore(dir.Combine("config.json"));

        store.Save(new AgentConfig { Token = "tok", Port = 4000 });
        var loaded = store.Load();

        Assert.Equal("tok", loaded.Token);
        Assert.Equal(4000, loaded.Port);
        Assert.False(File.Exists(store.Path + ".tmp"));
    }

    [Fact]
    public void SaveIntoUnwritableDirectoryThrowsConfigException()
    {
        using var dir = new TempDirectory();
        // A regular file sits where the config folder would be, so the folder cannot be created.
        dir.Write("blocker", "not a folder");
        var store = new ConfigStore(dir.Combine("blocker", "config.json"));

        var error = Assert.Throws<ConfigException>(() => store.Save(new AgentConfig()));

        Assert.Contains("Couldn't write", error.Message);
    }

    [Fact]
    public void FirstLoadIntoUnwritableDirectoryThrowsConfigException()
    {
        using var dir = new TempDirectory();
        dir.Write("blocker", "not a folder");
        var store = new ConfigStore(dir.Combine("blocker", "config.json"));

        Assert.Throws<ConfigException>(() => store.Load());
    }

    [Theory]
    [InlineData(0x0F, "0x0F")]
    [InlineData(0x11, "0x11")]
    [InlineData(0xB35B, "0xB35B")]
    [InlineData(0x0111, "0x0111")]
    public void HexFormatting(int value, string expected)
    {
        Assert.Equal(expected, HexNumberConverter.Format(value));
        Assert.True(HexNumberConverter.TryParse(expected, out var parsed));
        Assert.Equal(value, parsed);
    }
}
