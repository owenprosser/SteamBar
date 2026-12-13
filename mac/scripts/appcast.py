#!/usr/bin/env python3
"""Adds a release to SteamBar's Sparkle appcast (creating it if needed), newest first.

Used by .github/workflows/mac-release.yml; the appcast lives on the repository's `appcast` branch,
which the app reads from SUFeedURL in Resources/Info.plist.

    appcast.py APPCAST --version 1.2.3 --url URL --length BYTES --signature EDDSA --notes-url URL
"""
import argparse
import email.utils
import os
import re
import sys
from xml.sax.saxutils import escape, quoteattr

SKELETON = """<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>SteamBar</title>
    <link>https://github.com/owenprosser/SteamBar</link>
    <description>SteamBar for Mac updates</description>
    <language>en</language>
  </channel>
</rss>
"""


def item(args):
    notes = f'<p>See <a href="{escape(args.notes_url)}">the release notes on GitHub</a>.</p>'
    return f"""    <item>
      <title>Version {escape(args.version)}</title>
      <pubDate>{email.utils.formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{escape(args.version)}</sparkle:version>
      <sparkle:shortVersionString>{escape(args.version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{escape(args.min_os)}</sparkle:minimumSystemVersion>
      <sparkle:fullReleaseNotesLink>{escape(args.notes_url)}</sparkle:fullReleaseNotesLink>
      <description><![CDATA[{notes}]]></description>
      <enclosure url={quoteattr(args.url)} length={quoteattr(str(args.length))} type="application/octet-stream" sparkle:edSignature={quoteattr(args.signature)}/>
    </item>
"""


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("appcast")
    parser.add_argument("--version", required=True)
    parser.add_argument("--url", required=True)
    parser.add_argument("--length", required=True, type=int)
    parser.add_argument("--signature", required=True)
    parser.add_argument("--notes-url", required=True)
    parser.add_argument("--min-os", default="14.0")
    args = parser.parse_args(argv)

    if not re.fullmatch(r"\d+\.\d+\.\d+", args.version):
        sys.exit(f"version must look like 1.2.3, got {args.version!r}")
    text = open(args.appcast, encoding="utf-8").read() if os.path.exists(args.appcast) else SKELETON
    if f"<sparkle:version>{args.version}</sparkle:version>" in text:
        sys.exit(f"{args.appcast} already has version {args.version}")

    new = item(args)
    at = text.find("    <item>")
    if at < 0:
        at = text.index("  </channel>")
    text = text[:at] + new + text[at:]
    with open(args.appcast, "w", encoding="utf-8") as f:
        f.write(text)


if __name__ == "__main__":
    main()
