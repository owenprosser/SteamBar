namespace SteamBarAgent.Core.Desk;

/// <summary>
/// Decides when the agent hands the desk back to the Mac: when Steam's <c>RunningAppID</c> goes from
/// non-zero to 0 while the launched-from-Mac flag is set. The flag is set by <c>POST /launch</c> and
/// cleared when it fires. Games started directly on the PC never trigger a switch-back.
/// </summary>
/// <remarks>
/// If no game is seen running within <see cref="LaunchExpiry"/> of a launch request (the launch failed and the
/// Mac never switched the desk), the flag is dropped so a later PC-only session can't switch the desk away.
/// Thread-safe: <see cref="LaunchRequested"/> runs on HTTP threads, <see cref="Observe"/> on the poll timer.
/// </remarks>
public sealed class GameExitWatcher
{
    public static readonly TimeSpan LaunchExpiry = TimeSpan.FromMinutes(3);

    private readonly Lock _lock = new();
    private int _lastRunningAppId;
    private bool _launchedFromMac;
    private bool _gameSeenSinceLaunch;
    private DateTimeOffset _launchRequestedAt;

    public bool LaunchedFromMac
    {
        get
        {
            lock (_lock)
            {
                return _launchedFromMac;
            }
        }
    }

    /// <summary>Called for <c>POST /launch</c>.</summary>
    public void LaunchRequested(DateTimeOffset now)
    {
        lock (_lock)
        {
            _launchedFromMac = true;
            _gameSeenSinceLaunch = false;
            _launchRequestedAt = now;
        }
    }

    /// <summary>Feeds one poll of <c>RunningAppID</c>; true means "switch the desk to the Mac now".</summary>
    public bool Observe(int runningAppId, DateTimeOffset now)
    {
        lock (_lock)
        {
            var previous = _lastRunningAppId;
            _lastRunningAppId = runningAppId;

            if (!_launchedFromMac)
            {
                return false;
            }
            if (runningAppId != 0)
            {
                _gameSeenSinceLaunch = true;
            }
            if (previous != 0 && runningAppId == 0)
            {
                _launchedFromMac = false;
                return true;
            }
            if (!_gameSeenSinceLaunch && now - _launchRequestedAt > LaunchExpiry)
            {
                _launchedFromMac = false;
            }
            return false;
        }
    }
}
