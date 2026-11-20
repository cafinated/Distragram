# Distragram

Distragram is a personal iPhone client for Instagram Web. It keeps Instagram’s feed, profiles, stories and inbox in a persistent WebKit session. Its native controls follow the phone’s appearance and use a blue accent.

Open **Distragram.xcodeproj** in Xcode. Choose the Distragram scheme and your iPhone. See [installation and weekly renewal](INSTALLATION.md). Requires iOS 17 or later. No package installation, backend, database or developer subscription is required.

## Using the app

- Log in directly on Instagram. Use Instagram’s account settings to sign out server-side. To erase the local session for every account, choose **More → Clear login and site data**.
- The magnifying glass opens a profile by exact username. Messages and Home are accessible from More. Instagram supplies the other social controls and determines availability for each account.
- An identifiable Reel link opens a sheet. Tap Play, then Close to return. Distragram looks for one matching item in Instagram’s authenticated page and presents one video with WebKit playback controls. It never queries a private API. A source that cannot be matched, loaded, or played produces an unavailable state.
- Reel collections and Explore routes are blocked. The home shortcut requests Instagram’s Following variant. Recognized recommendation labels are hidden. Website changes, unlabeled overlays and experimental feed layouts can escape detection.

## Current limits

This is a development build. Authenticated DM playback, stories and private-account behavior need physical-device acceptance. Instagram may serve only streaming blobs or omit media metadata. The single-video sheet has playback and close controls. Reel likes, comments and shares depend on controls available in the originating feed or profile. Account lookup requires a known handle. The app has no push service. File choice depends on Instagram Web and the system picker. Calls, camera capture, third-party login flows and arbitrary embedded frames have limited support.

Read [research](RESEARCH.md), the [security audit](SECURITY_AUDIT.md), the [test report](TEST_REPORT.md) and [maintenance guide](MAINTENANCE.md). Distragram is independent of Instagram and Meta. The MIT license covers this repository’s code and icon. Instagram’s website and user content belong to their respective owners.
