# Distragram

Distragram is a personal iPhone client for Instagram Web. It keeps Instagram’s feed, profiles, stories and inbox in a persistent WebKit session. Its native controls follow the phone’s appearance and use a blue accent.

Open **Distragram.xcodeproj** in Xcode. Choose the Distragram scheme and your iPhone. See [installation and weekly renewal](INSTALLATION.md). Requires iOS 17 or later. No package installation, backend, database or developer subscription is required.

## Weekly renewal on your Mac

Connect and unlock the paired iPhone. In Finder, double-click **Renew Distragram.command** in this project folder. It uses Xcode and your existing Personal Team to build, sign, install over the current app and launch it. Keep the project together. Make a Finder alias if you want the launcher on your desktop. With the same team and bundle identifier, existing logins normally survive renewal. Instagram may separately ask you to sign in. [Installation and first-time setup](INSTALLATION.md)

## Using version 3.0

- Tap the edge chevron for Back, Home, Messages, Search profiles and Switch profile. Drag it across the screen to dock on either edge or up and down to change height. Its position survives relaunch.
- Choose **Switch profile → Add and sign in**. Give the profile a local nickname and sign in on Instagram’s own page. Each profile gets its own persistent WebKit store. Main profile keeps the original installation’s login. Clear this profile’s site data erases only that profile’s local sessions.
- Type part of a name in Search profiles. Instagram supplies matches from followed and public accounts. Distragram filters out discovery tiles.
- Open a shared Reel and tap the video to show or hide its controls. Use Play/Pause, Mute/Unmute, the 10-second skip buttons, or the bottom timeline to move within the video. The timeline becomes available when Instagram supplies a seekable range. The top-center × dismisses playback. Inline viewers may reload their originating page when closed.
- Reels start with sound enabled where media and device settings allow. Raising the actual iOS output volume unmutes the selected Reel. At maximum volume the hardware button cannot increase the level further; the on-screen Unmute button remains available.
- Home opens Instagram’s main page and resets the header when returning from another tab. For the Following feed, choose **edge menu → Following feed**. Recognized sponsored labels are hidden on feed and profile articles. Suggested labels and author-row Follow buttons identify non-followed home-feed posts. Captions remain visible. Instagram can serve unlabeled or differently structured posts, so complete ad removal cannot be guaranteed.

## Create a post or story

On Home, tap **+** beside the heart or swipe right from the left edge to open **Create**. Choose **Post** to open Instagram’s web editor using the selected Distragram profile. Tap **Select from computer** to choose media on your iPhone. Instagram provides the preview and available editing tools. You control the final Share step.

Choose **Story in Instagram** to hand off to the official Instagram app for Story capture and editing. This requires Instagram to be installed and signed into the account you want to use. The edge menu also offers **Create post** and **Back**.

## Current limits

This is a development build. Authenticated DM playback, stories and private-account behavior need physical-device acceptance. Instagram may serve only streaming blobs or omit media metadata. The single-video sheet has playback and close controls. Reel likes, comments and shares depend on controls available in the originating feed or profile. Search availability and ranking depend on Instagram’s mobile web interface. The app has no push service. File choice depends on Instagram Web and the system picker. Camera capture requires physical-device testing. Calls, third-party login flows and embedded frames have limited support.

Read [research](RESEARCH.md), the [security audit](SECURITY_AUDIT.md), the [test report](TEST_REPORT.md) and [maintenance guide](MAINTENANCE.md). Distragram is independent of Instagram and Meta. The MIT license covers this repository’s code and icon. Instagram’s website and user content belong to their respective owners.
