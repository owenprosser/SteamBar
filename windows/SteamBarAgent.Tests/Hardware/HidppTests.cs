using SteamBarAgent.Core.Hardware;

namespace SteamBarAgent.Tests.Hardware;

public class HidppTests
{
    internal static byte[] Padded(params byte[] prefix)
    {
        var report = new byte[20];
        prefix.CopyTo(report, 0);
        return report;
    }

    [Fact]
    public void GetFeatureRequestAsksRootForChangeHost()
    {
        Assert.Equal(Padded(0x11, 0xFF, 0x00, 0x0A, 0x18, 0x14), Hidpp.GetFeatureRequest(0x1814));
    }

    [Fact]
    public void ChangeHostRequestUsesZeroBasedHostIndex()
    {
        Assert.Equal(Padded(0x11, 0xFF, 0x0A, 0x1A, 0x01), Hidpp.ChangeHostRequest(0x0A, channel: 2));
        Assert.Equal(Padded(0x11, 0xFF, 0x09, 0x1A, 0x00), Hidpp.ChangeHostRequest(0x09, channel: 1));
        Assert.Equal(Padded(0x11, 0xFF, 0x09, 0x1A, 0x02), Hidpp.ChangeHostRequest(0x09, channel: 3));
    }

    [Theory]
    [InlineData(0)]
    [InlineData(4)]
    public void ChangeHostRejectsChannelsOutside1To3(int channel)
    {
        Assert.Throws<ArgumentOutOfRangeException>(() => Hidpp.ChangeHostRequest(0x09, channel));
    }

    [Fact]
    public void ParsesFeatureIndexUnsupportedAndError()
    {
        Assert.Equal(GetFeatureResult.Index(0x09), Hidpp.ParseGetFeature(Padded(0x11, 0xFF, 0x00, 0x0A, 0x09, 0x00, 0x01)));
        Assert.Equal(GetFeatureResult.Unsupported, Hidpp.ParseGetFeature(Padded(0x11, 0xFF, 0x00, 0x0A, 0x00)));
        Assert.Equal(GetFeatureResult.Error(0x05), Hidpp.ParseGetFeature(Padded(0x11, 0xFF, 0xFF, 0x00, 0x0A, 0x05)));
    }

    [Fact]
    public void IgnoresUnrelatedReports()
    {
        Assert.Null(Hidpp.ParseGetFeature(Padded(0x11, 0xFF, 0x05, 0x00, 0x01))); // another feature's notification
        Assert.Null(Hidpp.ParseGetFeature(Padded(0x11, 0xFF, 0x00, 0x01, 0x09))); // other software ID
        Assert.Null(Hidpp.ParseGetFeature([0x10, 0xFF, 0x00]));                   // short report
    }

    [Fact]
    public void RecognisesTheLongReportCollection()
    {
        Assert.True(Hidpp.IsLongReportCollection([0xFF430202], maxOutputReportLength: 20));
        Assert.True(Hidpp.IsLongReportCollection([0x00010006, 0xFF430202], maxOutputReportLength: 64));
        Assert.True(Hidpp.IsLongReportCollection([], maxOutputReportLength: 20));
        Assert.False(Hidpp.IsLongReportCollection([0x00010006], maxOutputReportLength: 20)); // keyboard collection
        Assert.False(Hidpp.IsLongReportCollection([0xFF430101], maxOutputReportLength: 7));  // short-report collection
        Assert.False(Hidpp.IsLongReportCollection([], maxOutputReportLength: 7));
    }
}

public class HidppChangeHostTests
{
    /// <summary>Answers Root.getFeature normally, then fails the next write, as a Bluetooth drop would.</summary>
    private sealed class LinkDropTransport(byte[] reply) : IHidppTransport
    {
        public List<byte[]> Written { get; } = [];

        public void Write(byte[] report)
        {
            Written.Add(report);
            if (Written.Count > 1)
            {
                throw new IOException("The device was disconnected.");
            }
        }

        public byte[]? Read(TimeSpan timeout) => reply;

        public void Dispose()
        {
        }
    }

    private sealed class FakeTransport(params byte[]?[] replies) : IHidppTransport
    {
        private readonly Queue<byte[]?> _replies = new(replies);

        public List<byte[]> Written { get; } = [];

        public void Write(byte[] report) => Written.Add(report);

        public byte[]? Read(TimeSpan timeout) => _replies.Count > 0 ? _replies.Dequeue() : null;

        public void Dispose()
        {
        }
    }

    private static readonly TimeSpan Timeout = TimeSpan.FromSeconds(2);

    [Fact]
    public void LooksUpFeatureThenSetsHost()
    {
        var transport = new FakeTransport(HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x09));

        HidppChangeHost.Send(transport, channel: 1, Timeout);

        Assert.Equal(
            [HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x18, 0x14), HidppTests.Padded(0x11, 0xFF, 0x09, 0x1A, 0x00)],
            transport.Written);
    }

    [Fact]
    public void SkipsUnrelatedReportsWhileWaiting()
    {
        var transport = new FakeTransport(
            HidppTests.Padded(0x11, 0xFF, 0x05, 0x00, 0x01),
            [0x01, 0x00, 0x04],
            HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x0B));

        HidppChangeHost.Send(transport, channel: 3, Timeout);

        Assert.Equal(HidppTests.Padded(0x11, 0xFF, 0x0B, 0x1A, 0x02), transport.Written[^1]);
    }

    [Fact]
    public void UnsupportedFeatureThrowsWithoutSwitching()
    {
        var transport = new FakeTransport(HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x00));

        var error = Assert.Throws<HidppException>(() => HidppChangeHost.Send(transport, 1, Timeout));

        Assert.Contains("does not support", error.Message);
        Assert.Single(transport.Written);
    }

    [Fact]
    public void HidppErrorThrowsWithCode()
    {
        var transport = new FakeTransport(HidppTests.Padded(0x11, 0xFF, 0xFF, 0x00, 0x0A, 0x05));

        var error = Assert.Throws<HidppException>(() => HidppChangeHost.Send(transport, 1, Timeout));

        Assert.Contains("0x05", error.Message);
    }

    [Fact]
    public void NoReplyThrowsTimeout()
    {
        var transport = new FakeTransport();

        var error = Assert.Throws<HidppException>(() => HidppChangeHost.Send(transport, 1, Timeout));

        Assert.Contains("No reply", error.Message);
    }

    [Fact]
    public void InvalidChannelThrowsBeforeWriting()
    {
        var transport = new FakeTransport();

        Assert.Throws<ArgumentOutOfRangeException>(() => HidppChangeHost.Send(transport, 0, Timeout));
        Assert.Empty(transport.Written);
    }

    [Fact]
    public void FailedChangeHostWriteAfterLookupIsNotAnError()
    {
        var transport = new LinkDropTransport(HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x09));

        HidppChangeHost.Send(transport, channel: 2, Timeout);

        Assert.Equal(HidppTests.Padded(0x11, 0xFF, 0x09, 0x1A, 0x01), transport.Written[^1]);
    }

    [Fact]
    public void TimedOutLookupRetriesOnDeviceIndexZeroAndSwitchesThere()
    {
        var transport = new FakeTransport(null, HidppTests.Padded(0x11, 0x00, 0x00, 0x0A, 0x09));

        HidppChangeHost.Send(transport, channel: 1, Timeout);

        Assert.Equal(
            [
                HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x18, 0x14),
                HidppTests.Padded(0x11, 0x00, 0x00, 0x0A, 0x18, 0x14),
                HidppTests.Padded(0x11, 0x00, 0x09, 0x1A, 0x00),
            ],
            transport.Written);
    }

    [Fact]
    public void ReplyFromIndexFFDuringTheZeroPhaseSwitchesOnFF()
    {
        // 0xFF request times out; the 0xFF reply then arrives while waiting on the 0x00 request.
        var transport = new FakeTransport(null, HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x09));

        HidppChangeHost.Send(transport, channel: 1, Timeout);

        Assert.Equal(HidppTests.Padded(0x11, 0xFF, 0x09, 0x1A, 0x00), transport.Written[^1]);
    }

    [Fact]
    public void NoReplyOnEitherIndexSendsNoChangeHost()
    {
        var transport = new FakeTransport();

        var error = Assert.Throws<HidppException>(() => HidppChangeHost.Send(transport, 1, Timeout));

        Assert.Contains("No reply", error.Message);
        Assert.Equal(
            [HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x18, 0x14), HidppTests.Padded(0x11, 0x00, 0x00, 0x0A, 0x18, 0x14)],
            transport.Written);
    }

    [Fact]
    public void UnsupportedOnIndexFFDoesNotRetryOnIndexZero()
    {
        var transport = new FakeTransport(HidppTests.Padded(0x11, 0xFF, 0x00, 0x0A, 0x00));

        Assert.Throws<HidppException>(() => HidppChangeHost.Send(transport, 1, Timeout));

        Assert.Single(transport.Written);
    }
}
