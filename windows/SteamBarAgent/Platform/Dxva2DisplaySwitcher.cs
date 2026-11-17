using System.ComponentModel;
using System.Runtime.InteropServices;
using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Hardware;

namespace SteamBarAgent.Platform;

/// <summary>
/// DDC/CI through the Monitor Configuration API (dxva2.dll): sets VCP 0x60 on every physical monitor
/// behind the primary display. The shared monitor is assumed to be the PC's primary display.
/// </summary>
public sealed class Dxva2DisplaySwitcher : IDisplaySwitcher
{
    public void SetInput(int value)
    {
        var monitor = NativeMethods.MonitorFromPoint(default, NativeMethods.MonitorDefaultToPrimary);
        if (!NativeMethods.GetNumberOfPhysicalMonitorsFromHMONITOR(monitor, out var count) || count == 0)
        {
            throw new Win32Exception(Marshal.GetLastPInvokeError(), "No DDC/CI-capable monitor on the primary display");
        }
        var monitors = new NativeMethods.PhysicalMonitor[count];
        if (!NativeMethods.GetPhysicalMonitorsFromHMONITOR(monitor, count, monitors))
        {
            throw new Win32Exception(Marshal.GetLastPInvokeError(), "GetPhysicalMonitorsFromHMONITOR failed");
        }
        try
        {
            var lastError = 0;
            var succeeded = 0;
            foreach (var physical in monitors)
            {
                if (NativeMethods.SetVCPFeature(physical.Handle, IDisplaySwitcher.InputSourceVcp, (uint)value))
                {
                    succeeded++;
                }
                else
                {
                    lastError = Marshal.GetLastPInvokeError();
                }
            }
            if (succeeded == 0)
            {
                throw new Win32Exception(lastError, $"SetVCPFeature(0x60, {HexNumberConverter.Format(value)}) failed");
            }
        }
        finally
        {
            NativeMethods.DestroyPhysicalMonitors(count, monitors);
        }
    }

    private static class NativeMethods
    {
        public const uint MonitorDefaultToPrimary = 1;

        [StructLayout(LayoutKind.Sequential)]
        public struct Point
        {
            public int X;
            public int Y;
        }

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct PhysicalMonitor
        {
            public IntPtr Handle;

            [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)]
            public string Description;
        }

        [DllImport("user32.dll")]
        public static extern IntPtr MonitorFromPoint(Point point, uint flags);

        [DllImport("dxva2.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetNumberOfPhysicalMonitorsFromHMONITOR(IntPtr monitor, out uint count);

        [DllImport("dxva2.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetPhysicalMonitorsFromHMONITOR(
            IntPtr monitor, uint count, [Out] PhysicalMonitor[] monitors);

        [DllImport("dxva2.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool SetVCPFeature(IntPtr physicalMonitor, byte vcpCode, uint newValue);

        [DllImport("dxva2.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool DestroyPhysicalMonitors(uint count, PhysicalMonitor[] monitors);
    }
}
