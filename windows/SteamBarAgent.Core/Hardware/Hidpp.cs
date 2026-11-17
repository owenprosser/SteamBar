namespace SteamBarAgent.Core.Hardware;

public enum GetFeatureStatus { Index, Unsupported, Error }

/// <summary>Reply to Root.getFeature: the feature's index, "not supported", or a HID++ error code.</summary>
public readonly record struct GetFeatureResult(GetFeatureStatus Status, byte Value)
{
    public static GetFeatureResult Index(byte index) => new(GetFeatureStatus.Index, index);

    public static GetFeatureResult Unsupported { get; } = new(GetFeatureStatus.Unsupported, 0);

    public static GetFeatureResult Error(byte code) => new(GetFeatureStatus.Error, code);
}

/// <summary>
/// Logitech HID++ 2.0 long reports as used over direct Bluetooth:
/// <c>[0x11, deviceIndex 0xFF, featureIndex, (function &lt;&lt; 4) | softwareId, params × 16]</c>.
/// Feature index 0 is Root; Root function 0 (getFeature) takes a 16-bit feature ID and returns its index
/// in params[0] (0 = unsupported). Errors come back as <c>[0x11, dev, 0xFF, featureIndex, functionByte, code, …]</c>.
/// </summary>
public static class Hidpp
{
    public const byte LongReportId = 0x11;
    public const int LongReportLength = 20;
    public const byte DeviceIndex = 0xFF;
    public const ushort ChangeHostFeature = 0x1814;
    public const byte SoftwareId = 0x0A;

    /// <summary>Usage page and usage of the Bluetooth HID++ long-report collection.</summary>
    public const ushort UsagePage = 0xFF43;
    public const ushort Usage = 0x0202;

    private const byte RootFeatureIndex = 0x00;
    private const byte ErrorFeatureIndex = 0xFF;

    /// <summary>Root.getFeature(feature): asks which index the device uses for <paramref name="feature"/>.</summary>
    public static byte[] GetFeatureRequest(ushort feature) =>
        Request(RootFeatureIndex, function: 0, (byte)(feature >> 8), (byte)(feature & 0xFF));

    /// <summary>ChangeHost.setCurrentHost: <paramref name="channel"/> is the Easy-Switch number printed on the device (1–3).</summary>
    public static byte[] ChangeHostRequest(byte featureIndex, int channel)
    {
        ArgumentOutOfRangeException.ThrowIfLessThan(channel, 1);
        ArgumentOutOfRangeException.ThrowIfGreaterThan(channel, 3);
        return Request(featureIndex, function: 1, (byte)(channel - 1));
    }

    /// <summary>Interprets a reply to <see cref="GetFeatureRequest"/>; null if the report is something else.</summary>
    public static GetFeatureResult? ParseGetFeature(ReadOnlySpan<byte> report)
    {
        if (report.Length < 7 || report[0] != LongReportId)
        {
            return null;
        }
        const byte requestFunctionByte = (0 << 4) | SoftwareId;
        if (report[2] == ErrorFeatureIndex && report[3] == RootFeatureIndex && report[4] == requestFunctionByte)
        {
            return GetFeatureResult.Error(report[5]);
        }
        if (report[2] != RootFeatureIndex || report[3] != requestFunctionByte)
        {
            return null;
        }
        return report[4] == 0 ? GetFeatureResult.Unsupported : GetFeatureResult.Index(report[4]);
    }

    /// <summary>
    /// Whether a HID top-level collection is the one to talk HID++ long reports on: its usages include
    /// 0xFF43/0x0202, or (if usages could not be read) its output reports are exactly 20 bytes.
    /// <paramref name="usages"/> holds <c>(usagePage &lt;&lt; 16) | usage</c> values.
    /// </summary>
    public static bool IsLongReportCollection(IEnumerable<uint> usages, int maxOutputReportLength)
    {
        const uint longCollection = ((uint)UsagePage << 16) | Usage;
        var list = usages.ToList();
        return list.Contains(longCollection) || (list.Count == 0 && maxOutputReportLength == LongReportLength);
    }

    private static byte[] Request(byte featureIndex, byte function, params byte[] parameters)
    {
        var report = new byte[LongReportLength];
        report[0] = LongReportId;
        report[1] = DeviceIndex;
        report[2] = featureIndex;
        report[3] = (byte)((function << 4) | SoftwareId);
        parameters.AsSpan(0, Math.Min(parameters.Length, LongReportLength - 4)).CopyTo(report.AsSpan(4));
        return report;
    }
}
