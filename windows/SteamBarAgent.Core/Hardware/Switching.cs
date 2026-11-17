namespace SteamBarAgent.Core.Hardware;

/// <summary>Switches the shared monitor's input source (DDC/CI VCP 0x60).</summary>
public interface IDisplaySwitcher
{
    /// <summary>VCP code for the monitor's input source.</summary>
    public const byte InputSourceVcp = 0x60;

    /// <summary><paramref name="value"/> is the monitor-specific input code, e.g. 0x0F for DisplayPort 1.</summary>
    void SetInput(int value);
}

/// <summary>Moves a Logitech Easy-Switch device to another host channel (HID++ Change Host).</summary>
public interface IHostSwitcher
{
    /// <summary><paramref name="channel"/> is the Easy-Switch number printed on the device (1–3). Blocks; call off the UI thread.</summary>
    void SwitchHost(int productId, int channel);
}
