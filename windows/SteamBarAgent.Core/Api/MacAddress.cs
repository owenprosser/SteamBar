using System.Net;
using System.Net.NetworkInformation;

namespace SteamBarAgent.Core.Api;

/// <summary>One network adapter: its IP addresses and hardware address.</summary>
public sealed record AdapterInfo(IReadOnlyList<IPAddress> Addresses, byte[] PhysicalAddress);

/// <summary>Host name and Wake-on-LAN MAC address reported by <c>GET /status</c>.</summary>
public interface INetworkInfo
{
    string HostName { get; }

    /// <summary>"AA:BB:CC:DD:EE:FF" of the adapter that owns <paramref name="localAddress"/>, or "" if unknown.</summary>
    string MacAddressFor(IPAddress? localAddress);
}

public static class MacAddress
{
    /// <summary>Upper-case, colon-separated; "" for an empty address.</summary>
    public static string Format(ReadOnlySpan<byte> bytes) => Convert.ToHexString(bytes) switch
    {
        "" => "",
        var hex => string.Join(':', hex.Chunk(2).Select(pair => new string(pair))),
    };

    /// <summary>MAC of the adapter that has <paramref name="localAddress"/>; "" if none matches.</summary>
    public static string ForLocalAddress(IPAddress? localAddress, IEnumerable<AdapterInfo> adapters)
    {
        if (localAddress is null)
        {
            return "";
        }
        if (localAddress.IsIPv4MappedToIPv6)
        {
            localAddress = localAddress.MapToIPv4();
        }
        var match = adapters.FirstOrDefault(adapter =>
            adapter.PhysicalAddress.Length > 0 && adapter.Addresses.Any(address => address.Equals(localAddress)));
        return match is null ? "" : Format(match.PhysicalAddress);
    }
}

/// <summary><see cref="INetworkInfo"/> from <see cref="NetworkInterface"/> (works on Windows, macOS and Linux).</summary>
public sealed class SystemNetworkInfo : INetworkInfo
{
    public string HostName => Environment.MachineName;

    public string MacAddressFor(IPAddress? localAddress)
    {
        try
        {
            return MacAddress.ForLocalAddress(localAddress, NetworkInterface.GetAllNetworkInterfaces().Select(nic => new AdapterInfo(
                nic.GetIPProperties().UnicastAddresses.Select(unicast => unicast.Address).ToList(),
                nic.GetPhysicalAddress().GetAddressBytes())).ToList());
        }
        catch (Exception ex) when (ex is NetworkInformationException or InvalidOperationException or NotSupportedException
                                       or PlatformNotSupportedException or System.ComponentModel.Win32Exception)
        {
            return ""; // the MAC is only used for Wake-on-LAN; never fail /status over it
        }
    }
}
