using HidSharp;
using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Hardware;

namespace SteamBarAgent.Platform;

/// <summary>HID++ Change Host over the device's Bluetooth HID++ collection, via HidSharp.</summary>
public sealed class HidSharpHostSwitcher : IHostSwitcher
{
    private const int LogitechVendorId = 0x046D;

    public void SwitchHost(int productId, int channel)
    {
        var candidates = DeviceList.Local.GetHidDevices(LogitechVendorId, productId)
            .Where(IsLongReportCollection)
            .ToList();
        if (candidates.Count == 0)
        {
            throw new HidppException(
                $"No HID++ connection to {HexNumberConverter.Format(productId)}; is it connected to this PC?");
        }
        Exception? lastError = null;
        foreach (var device in candidates)
        {
            try
            {
                if (!device.TryOpen(out HidStream stream))
                {
                    lastError = new HidppException($"Couldn't open {device.DevicePath}");
                    continue;
                }
                using var transport = new HidSharpTransport(
                    stream, device.GetMaxInputReportLength(), device.GetMaxOutputReportLength());
                HidppChangeHost.Send(transport, channel, HidppChangeHost.DefaultTimeout);
                return;
            }
            catch (Exception ex) when (ex is HidppException or IOException or UnauthorizedAccessException or TimeoutException)
            {
                lastError = ex;
            }
        }
        throw lastError!;
    }

    private static bool IsLongReportCollection(HidDevice device)
    {
        try
        {
            var usages = device.GetReportDescriptor().DeviceItems.SelectMany(item => item.Usages.GetAllValues());
            return Hidpp.IsLongReportCollection(usages, device.GetMaxOutputReportLength());
        }
        catch (Exception)
        {
            // HidSharp throws various exception types for collections it can't describe; fall back to
            // the report length alone, as Hidpp.IsLongReportCollection does for empty usages.
            try
            {
                return device.GetMaxOutputReportLength() == Hidpp.LongReportLength;
            }
            catch (Exception)
            {
                return false;
            }
        }
    }

    private sealed class HidSharpTransport(HidStream stream, int maxInputReportLength, int maxOutputReportLength)
        : IHidppTransport
    {
        /// <remarks>
        /// Windows WriteFile on a HID handle requires a buffer of exactly the collection's
        /// MaxOutputReportLength, so the 20-byte HID++ long report (report ID 0x11 first) is zero-padded to it.
        /// </remarks>
        public void Write(byte[] report)
        {
            if (maxOutputReportLength > report.Length)
            {
                var padded = new byte[maxOutputReportLength];
                report.CopyTo(padded, 0);
                report = padded;
            }
            stream.Write(report);
        }

        /// <remarks>
        /// The input buffer is at least MaxInputReportLength; a longer report is trimmed to the 20-byte
        /// HID++ long report so callers always parse the first 20 bytes.
        /// </remarks>
        public byte[]? Read(TimeSpan timeout)
        {
            stream.ReadTimeout = Math.Max(1, (int)timeout.TotalMilliseconds);
            var buffer = new byte[Math.Max(maxInputReportLength, Hidpp.LongReportLength)];
            try
            {
                var count = stream.Read(buffer, 0, buffer.Length);
                return buffer[..Math.Min(count, Hidpp.LongReportLength)];
            }
            catch (TimeoutException)
            {
                return null;
            }
        }

        public void Dispose() => stream.Dispose();
    }
}
