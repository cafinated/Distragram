# Distragram

Distragram is a personal iPhone client for Instagram Web. It keeps Instagram’s feed, profiles, stories and inbox in a persistent WebKit session. Its native controls follow the phone’s appearance and use a blue accent.

Open **Distragram.xcodeproj** in Xcode. Choose the Distragram scheme and your iPhone. See [installation and weekly renewal](INSTALLATION.md). Requires iOS 17 or later. No package installation, backend, database or developer subscription is required.

## Using the app

- Log in directly on Instagram. Use Instagram’s account settings to sign out server-side. To erase the local session for every account, choose **side menu → Clear login and site data**.
- Tap the chevron on the right for Search profiles, Back, Messages, Home and Reload. Type part of a name in Instagram’s search field. Instagram supplies the matches, including accounts you do not follow. Distragram shows profile links and hides discovery tiles. Instagram supplies the other social controls and determines availability for each account.
- An identifiable Reel link opens a sheet. Tap Play, then Close to return. Distragram looks for one matching item in Instagram’s authenticated page and presents one video with WebKit playback controls. It never queries a private API. In a chat viewer without a permalink, Distragram can pin the single video centered on screen, including a stream tied to that page. Close returns to the originating page. Closing an inline viewer reloads it and may reset its scroll position. Ambiguous viewers can still produce an unavailable state.
- Reel collections and Explore discovery routes are blocked. The account-search route is allowed. The home shortcut requests Instagram’s Following variant. Recognized recommendation labels are hidden. Website changes, unlabeled overlays and experimental feed layouts can escape detection.

## Current limits

This is a development build. Authenticated DM playback, stories and private-account behavior need physical-device acceptance. Instagram may serve only streaming blobs or omit media metadata. The single-video sheet has playback and close controls. Reel likes, comments and shares depend on controls available in the originating feed or profile. Search availability and ranking depend on Instagram’s mobile web interface. The app has no push service. File choice depends on Instagram Web and the system picker. Calls, camera capture, third-party login flows and arbitrary embedded frames have limited support.

Read [research](RESEARCH.md), the [security audit](SECURITY_AUDIT.md), the [test report](TEST_REPORT.md) and [maintenance guide](MAINTENANCE.md). Distragram is independent of Instagram and Meta. The MIT license covers this repository’s code and icon. Instagram’s website and user content belong to their respective owners.
