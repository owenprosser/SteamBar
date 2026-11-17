using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Desk;
using SteamBarAgent.Core.Hardware;

namespace SteamBarAgent.Tests.Desk;

public sealed class FakeDisplaySwitcher : IDisplaySwitcher
{
    public List<int> Inputs { get; } = [];

    public Exception? Failure { get; set; }

    public void SetInput(int value)
    {
        Inputs.Add(value);
        if (Failure is not null)
        {
            throw Failure;
        }
    }
}

public sealed class FakeHostSwitcher : IHostSwitcher
{
    public List<(int ProductId, int Channel)> Calls { get; } = [];

    public HashSet<int> Failing { get; } = [];

    public void SwitchHost(int productId, int channel)
    {
        Calls.Add((productId, channel));
        if (Failing.Contains(productId))
        {
            throw new HidppException("No reply to HID++ getFeature(0x1814)");
        }
    }
}

public class DeskSwitcherTests
{
    private static readonly AgentConfig Config = new()
    {
        MacInput = 0x0F,
        PcInput = 0x11,
        Devices =
        [
            new DeviceConfig { Name = "MX Keys", ProductId = 0xB35B, MacChannel = 1, PcChannel = 2, Enabled = true },
            new DeviceConfig { Name = "Mouse", ProductId = 0xB034, MacChannel = 3, PcChannel = 1, Enabled = true },
            new DeviceConfig { Name = "Off", ProductId = 0x1234, MacChannel = 1, PcChannel = 2, Enabled = false },
        ],
    };

    [Fact]
    public void SwitchToMacUsesMacInputAndChannelsOfEnabledDevices()
    {
        var display = new FakeDisplaySwitcher();
        var hosts = new FakeHostSwitcher();

        var report = new DeskSwitcher(display, hosts, () => Config).SwitchTo(DeskSide.Mac);

        Assert.True(report.Succeeded);
        Assert.Equal(DeskSide.Mac, report.Side);
        Assert.Equal([0x0F], display.Inputs);
        Assert.Equal([(0xB35B, 1), (0xB034, 3)], hosts.Calls);
    }

    [Fact]
    public void SwitchToPcUsesPcInputAndChannels()
    {
        var display = new FakeDisplaySwitcher();
        var hosts = new FakeHostSwitcher();

        new DeskSwitcher(display, hosts, () => Config).SwitchTo(DeskSide.Pc);

        Assert.Equal([0x11], display.Inputs);
        Assert.Equal([(0xB35B, 2), (0xB034, 1)], hosts.Calls);
    }

    [Fact]
    public void DisplayFailureStillSwitchesDevices()
    {
        var display = new FakeDisplaySwitcher { Failure = new InvalidOperationException("SetVCPFeature failed") };
        var hosts = new FakeHostSwitcher();

        var report = new DeskSwitcher(display, hosts, () => Config).SwitchTo(DeskSide.Mac);

        Assert.False(report.Succeeded);
        Assert.Equal(["Display (input 0x0F): SetVCPFeature failed"], report.Failures);
        Assert.Equal(2, hosts.Calls.Count);
    }

    [Fact]
    public void OneDeviceFailingDoesNotStopTheNext()
    {
        var display = new FakeDisplaySwitcher();
        var hosts = new FakeHostSwitcher { Failing = { 0xB35B } };

        var report = new DeskSwitcher(display, hosts, () => Config).SwitchTo(DeskSide.Mac);

        Assert.Equal(["MX Keys (channel 1): No reply to HID++ getFeature(0x1814)"], report.Failures);
        Assert.Equal([(0xB35B, 1), (0xB034, 3)], hosts.Calls);
    }

    [Fact]
    public void ReadsConfigAtSwitchTime()
    {
        var display = new FakeDisplaySwitcher();
        var current = Config;
        var switcher = new DeskSwitcher(display, new FakeHostSwitcher(), () => current);

        current = Config with { MacInput = 0x1B };
        switcher.SwitchTo(DeskSide.Mac);

        Assert.Equal([0x1B], display.Inputs);
    }
}
