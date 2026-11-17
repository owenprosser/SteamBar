using SteamBarAgent.Core.Desk;

namespace SteamBarAgent.Tests.Desk;

public class GameExitWatcherTests
{
    private static readonly DateTimeOffset T0 = new(2026, 11, 17, 20, 0, 0, TimeSpan.Zero);

    private static List<bool> Feed(GameExitWatcher watcher, params int[] polls) =>
        polls.Select((appId, i) => watcher.Observe(appId, T0.AddSeconds(i + 1))).ToList();

    [Fact]
    public void GameStartedOnThePcNeverSwitches()
    {
        var watcher = new GameExitWatcher();

        Assert.Equal([false, false, false, false], Feed(watcher, 0, 570, 570, 0));
        Assert.False(watcher.LaunchedFromMac);
    }

    [Fact]
    public void LaunchedFromMacSwitchesOnceWhenTheGameExits()
    {
        var watcher = new GameExitWatcher();
        watcher.LaunchRequested(T0);

        Assert.Equal([false, false, false, true], Feed(watcher, 0, 1145350, 1145350, 0));
        Assert.False(watcher.LaunchedFromMac);
        Assert.Equal([false, false], Feed(watcher, 570, 0));
    }

    [Fact]
    public void SwitchingBetweenGamesIsNotAnExit()
    {
        var watcher = new GameExitWatcher();
        watcher.LaunchRequested(T0);

        Assert.Equal([false, false, true], Feed(watcher, 1145350, 570, 0));
    }

    [Fact]
    public void FlagIsSetUntilFired()
    {
        var watcher = new GameExitWatcher();
        Assert.False(watcher.LaunchedFromMac);

        watcher.LaunchRequested(T0);
        Assert.True(watcher.LaunchedFromMac);
    }

    [Fact]
    public void LaunchThatNeverStartsAGameExpires()
    {
        var watcher = new GameExitWatcher();
        watcher.LaunchRequested(T0);

        Assert.False(watcher.Observe(0, T0 + GameExitWatcher.LaunchExpiry));
        Assert.True(watcher.LaunchedFromMac);
        Assert.False(watcher.Observe(0, T0 + GameExitWatcher.LaunchExpiry + TimeSpan.FromSeconds(1)));
        Assert.False(watcher.LaunchedFromMac);

        Assert.False(watcher.Observe(570, T0 + TimeSpan.FromHours(1)));
        Assert.False(watcher.Observe(0, T0 + TimeSpan.FromHours(2)));
    }

    [Fact]
    public void LongGameSessionsDoNotExpire()
    {
        var watcher = new GameExitWatcher();
        watcher.LaunchRequested(T0);

        Assert.False(watcher.Observe(1145350, T0.AddSeconds(20)));
        Assert.False(watcher.Observe(1145350, T0.AddHours(3)));
        Assert.True(watcher.Observe(0, T0.AddHours(3).AddSeconds(1)));
    }
}
