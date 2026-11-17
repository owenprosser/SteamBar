using System.Net;
using SteamBarAgent.Core.Api;

namespace SteamBarAgent.Tests.Api;

public class MacAddressTests
{
    private static readonly AdapterInfo Ethernet = new(
        [IPAddress.Parse("192.168.1.20"), IPAddress.Parse("fe80::1")], [0xAA, 0xBB, 0xCC, 0x0D, 0x0E, 0x0F]);

    private static readonly AdapterInfo Wifi = new(
        [IPAddress.Parse("10.0.0.5")], [0x11, 0x22, 0x33, 0x44, 0x55, 0x66]);

    private static readonly AdapterInfo Loopback = new([IPAddress.Loopback], []);

    [Fact]
    public void FormatsUpperCaseWithColons()
    {
        Assert.Equal("AA:BB:CC:0D:0E:0F", MacAddress.Format([0xAA, 0xBB, 0xCC, 0x0D, 0x0E, 0x0F]));
        Assert.Equal("", MacAddress.Format([]));
    }

    [Fact]
    public void PicksTheAdapterThatOwnsTheLocalAddress()
    {
        Assert.Equal("11:22:33:44:55:66", MacAddress.ForLocalAddress(IPAddress.Parse("10.0.0.5"), [Ethernet, Wifi]));
        Assert.Equal("AA:BB:CC:0D:0E:0F", MacAddress.ForLocalAddress(IPAddress.Parse("192.168.1.20"), [Ethernet, Wifi]));
    }

    [Fact]
    public void UnwrapsIpv4MappedAddresses()
    {
        Assert.Equal("AA:BB:CC:0D:0E:0F",
            MacAddress.ForLocalAddress(IPAddress.Parse("192.168.1.20").MapToIPv6(), [Wifi, Ethernet]));
    }

    [Fact]
    public void UnknownOrLoopbackGivesEmptyString()
    {
        Assert.Equal("", MacAddress.ForLocalAddress(IPAddress.Parse("172.16.0.1"), [Ethernet, Wifi]));
        Assert.Equal("", MacAddress.ForLocalAddress(IPAddress.Loopback, [Loopback]));
        Assert.Equal("", MacAddress.ForLocalAddress(null, [Ethernet]));
    }

    [Fact]
    public void SystemNetworkInfoReportsMachineName()
    {
        Assert.Equal(Environment.MachineName, new SystemNetworkInfo().HostName);
        Assert.Equal("", new SystemNetworkInfo().MacAddressFor(IPAddress.Loopback));
    }
}
