using SteamBarAgent.Core.Config;
using SteamBarAgent.Core.Hardware;

namespace SteamBarAgent.Core.Desk;

public enum DeskSide { Mac, Pc }

/// <summary>Outcome of a desk switch; each failed step is listed, the others still ran.</summary>
public sealed record SwitchReport(DeskSide Side, IReadOnlyList<string> Failures)
{
    public bool Succeeded => Failures.Count == 0;
}

/// <summary>
/// Hands the desk to one side: the monitor input first, then each enabled device's channel.
/// Every step is independent: a DDC failure is reported but HID++ is still attempted, and vice versa.
/// </summary>
public sealed class DeskSwitcher(IDisplaySwitcher display, IHostSwitcher hosts, Func<AgentConfig> config)
{
    private readonly Lock _lock = new();

    public SwitchReport SwitchTo(DeskSide side)
    {
        lock (_lock) // tray click and game exit could overlap; HID++ handles are exclusive
        {
            var current = config();
            var failures = new List<string>();
            var input = side == DeskSide.Mac ? current.MacInput : current.PcInput;
            try
            {
                display.SetInput(input);
            }
            catch (Exception ex)
            {
                failures.Add($"Display (input {HexNumberConverter.Format(input)}): {ex.Message}");
            }
            foreach (var device in current.Devices.Where(d => d.Enabled))
            {
                var channel = side == DeskSide.Mac ? device.MacChannel : device.PcChannel;
                try
                {
                    hosts.SwitchHost(device.ProductId, channel);
                }
                catch (Exception ex)
                {
                    var name = string.IsNullOrWhiteSpace(device.Name) ? HexNumberConverter.Format(device.ProductId) : device.Name;
                    failures.Add($"{name} (channel {channel}): {ex.Message}");
                }
            }
            return new SwitchReport(side, failures);
        }
    }
}
