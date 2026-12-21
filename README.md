# Live TV for Apple TV (tvOS)

**Website:** https://livetv-tvos-site.vercel.app

A free, open-source live-TV player for Apple TV, written in SwiftUI. It browses and plays thousands of public live channels from around the world (news such as BBC News, Al Jazeera, DW, France 24; sports, movies, kids, music and more) using `AVPlayer` + HLS.

**No account, no API key, no subscription.** Channel and stream lists come from the open [iptv-org](https://github.com/iptv-org/iptv) public API (`https://iptv-org.github.io/api/`).

## Important: availability is not guaranteed

- This app **does not host, own, or control any streams or channels**. It only reads a public playlist and plays the URLs in it.
- Streams are run by third parties. Some are **geo-blocked** (marked `GEO` in the app), some are not 24/7, and some go offline without notice. The app automatically tries the next stream of a channel and shows a clear error with Retry when none work.
- Channel names and logos belong to their respective owners.
- Please make sure that watching a given channel is allowed where you live.

## Features

- **Home**: Resume last channel, Continue Watching, My Favorites, Featured, category rows (News, Sports, Movies, Kids, Music, ...) and popular-country rows.
- **Browse** by Category, Country and Language, with channel grids and logos.
- **Search** by channel name, country or category.
- **Favorites** and **Recently Watched**, stored locally (long-press a channel for a menu).
- **Player**: quality picker (Auto, 2160p, 1080p, 720p, 480p, 360p), info banner, Up/Down to zap to the next/previous channel, Left/Right or click for controls (Previous, Favorite, Next Source, Next), loading indicator, automatic fallback to the next stream, Try Again / Next Channel / Close on failure, remembers the last channel, Play/Pause.
- The quality picker caps the resolution the player may choose from a stream's variants. It only helps on multi-quality (adaptive HLS) streams; a stream that offers a single quality can't be lowered or raised.
- Per-stream `user_agent` and `referrer` from the data are sent as HTTP headers.
- **Settings**: refresh channel list, hide categories, clear favorites / recents / everything, about and attribution.
- Offline/empty/error states; the channel list is cached on disk (refreshed after 24 h or on demand) and used when offline.
- Closed channels and NSFW channels are filtered out. Only HLS (`.m3u8`) streams are used, since `AVPlayer` cannot play DASH.

## Build

Requirements: Xcode 15+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).

```bash
xcodegen generate
xcodebuild -project LiveTV.xcodeproj -scheme LiveTV \
  -destination 'generic/platform=tvOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Or open `LiveTV.xcodeproj` in Xcode and run it on an Apple TV simulator. The project is tvOS-only (deployment target 17.0, Swift 5 language mode).

## Notes

- `NSAllowsArbitraryLoads` is enabled because many public streams and logos are served over plain HTTP.
- tvOS apps have no persistent Documents folder: the channel cache lives in `Caches` (the system may purge it; the app then downloads it again, about 20 MB) and favorites/recents use `UserDefaults` (ids only).
- There is no app icon / Top Shelf artwork yet; add them to an asset catalog before submitting to the App Store.
- A `.env.example` is included only by convention. This app needs no secrets.

## Credits

Channel data: [iptv-org/iptv](https://github.com/iptv-org/iptv) and [iptv-org/api](https://github.com/iptv-org/api) (Unlicense / public domain data). This project is not affiliated with iptv-org or any broadcaster.
