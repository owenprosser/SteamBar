using System.Diagnostics;

namespace SteamBarAgent.Core.Hardware;

public sealed class HidppException(string message) : Exception(message);

/// <summary>An open HID++ long-report collection of one device.</summary>
public interface IHidppTransport : IDisposable
{
    void Write(byte[] report);

    /// <summary>Next input report (report ID first), or null if none arrives within <paramref name="timeout"/>.</summary>
    byte[]? Read(TimeSpan timeout);
}

/// <summary>Moves a device to another Easy-Switch channel: look up feature 0x1814, then call setCurrentHost.</summary>
public static class HidppChangeHost
{
    public static readonly TimeSpan DefaultTimeout = TimeSpan.FromSeconds(2);

    /// <summary>Device index tried after <see cref="Hidpp.DeviceIndex"/> (0xFF) times out; some Bluetooth devices answer on 0x00.</summary>
    private const byte FallbackDeviceIndex = 0x00;

    /// <exception cref="HidppException">No reply in time, Change Host unsupported, or a HID++ error.</exception>
    public static void Send(IHidppTransport transport, int channel, TimeSpan timeout)
    {
        var request = Hidpp.ChangeHostRequest(0, channel); // validates the channel before any I/O

        // Each device index gets its own full timeout; only a timeout moves on to the next index.
        var (deviceIndex, featureIndex) = LookUpFeature(transport, Hidpp.DeviceIndex, timeout)
            ?? LookUpFeature(transport, FallbackDeviceIndex, timeout)
            ?? throw new HidppException("No reply to HID++ getFeature(0x1814)");

        request[1] = deviceIndex;
        request[2] = featureIndex;
        try
        {
            transport.Write(request);
        }
        catch (Exception)
        {
            // The device drops the Bluetooth link as it switches, so this write may fail. That is expected;
            // the switch has been requested, so it is not reported as an error.
        }
    }

    /// <summary>Returns the device index the reply came from (report[1]) and its feature index; null on timeout; throws on unsupported or error.</summary>
    private static (byte DeviceIndex, byte FeatureIndex)? LookUpFeature(IHidppTransport transport, byte deviceIndex, TimeSpan timeout)
    {
        var getFeature = Hidpp.GetFeatureRequest(Hidpp.ChangeHostFeature);
        getFeature[1] = deviceIndex;
        transport.Write(getFeature);

        var clock = Stopwatch.StartNew();
        while (true)
        {
            var remaining = timeout - clock.Elapsed;
            var report = remaining > TimeSpan.Zero ? transport.Read(remaining) : null;
            if (report is null)
            {
                return null;
            }
            var result = Hidpp.ParseGetFeature(report);
            switch (result?.Status)
            {
                case null:
                    continue; // unrelated report (key events, battery notifications…)
                case GetFeatureStatus.Unsupported:
                    throw new HidppException("Device does not support HID++ Change Host (0x1814)");
                case GetFeatureStatus.Error:
                    throw new HidppException($"HID++ error 0x{result.Value.Value:X2} from getFeature");
                case GetFeatureStatus.Index:
                    return (report[1], result.Value.Value); // reply's device index, which may differ from the one asked
            }
        }
    }
}
