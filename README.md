# Distragram

[![A friend's Reel is opened and played. Two swipes up load nothing. Closing it returns to the chat.](docs/preview.webp)](https://github.com/cafinated/cafinated/blob/main/films/distragram.mp4)

[Watch the film](https://github.com/cafinated/cafinated/blob/main/films/distragram.mp4)

<sub>The film shows the real app around a stand-in chat page with invented people, not Instagram itself.</sub>

## Why it exists

A friend sends you one Reel. You open it, and the player already has the next one lined up. Hiding a button or blocking a swipe doesn't fix that, because the player still decides what comes next.

So Distragram locks the player to the Reel you opened. It plays that one, stops at the end, and closing it takes you back to the chat. The [research notes](RESEARCH.md) cover the other approaches I looked at.

## What it is

Distragram is a personal iPhone client for Instagram Web. It keeps Instagram’s feed, profiles, stories and inbox in a persistent WebKit session. Its native controls follow the phone’s appearance and use a blue accent.

- **One Reel at a time:** open a shared Reel, watch it, close it.
- **Search without the discovery grid:** only the people you look for.
- **Several profiles:** each keeps its own separate login.
- **Create:** edit photos, videos and stories on the phone before you post.

## Install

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

On Home, tap **+** beside the heart or swipe right from the left edge to open **Create**.

- **Edit post** opens Distragram’s editor. For photos, crop or rotate, apply a look, adjust exposure and color, position and size text, or draw with a choice of ink colors and undo. For videos, choose an aspect ratio, set a trim range, and mix an audio file from Files with the original sound. Choose **Prepare post** to export, then **Continue to post**. In Instagram’s web editor, tap its media selection button to attach the edited file on iOS 18.4 or later. You control the final Share step. On older iOS versions, export the file and select it manually in the web editor.
- **Edit story** uses the same local tools and starts photos and videos in a 9:16 crop. **Prepare story** enables saving or exporting the draft and publishing through the Mac companion. Instagram’s licensed music library and interactive stickers are outside this flow.
- **Post with Instagram web editor** opens the existing composer using the selected Distragram profile.

### Publish a Story with your Mac

1. Put your iPhone and Mac on the same Wi-Fi. The Mac needs Python 3.11 or later and FFmpeg.
2. On the Mac, double-click **Publish Distragram Stories.command**. Confirm your Mac’s Wi-Fi IPv4 address and sign in to Instagram in Terminal. The companion uses instagrapi’s unofficial mobile login and holds the Instagram session in memory while that window is open.
3. On the iPhone, choose **Create → Edit story → Prepare story → Publish Story**. Allow local network access if prompted, paste the pairing code from Terminal, and tap **Connect to Mac**.
4. Check the account shown on the iPhone, then confirm **Publish Story**. Keep the Mac window open until the app confirms publishing. If the connection drops after confirmation, check your Story before retrying.

Treat the pairing code as private. It authorizes publishing to the account shown on the Mac and expires when you close the companion. The pairing code pins the Mac’s temporary TLS certificate. The iPhone sends the edited JPEG or MP4 and the pairing token to the paired Mac. The iPhone keeps the code in memory for the current Distragram profile view.

## Current limits

This is a development build. Authenticated DM playback, stories and private-account behavior need physical-device acceptance. Instagram may serve only streaming blobs or omit media metadata. The single-video sheet has playback and close controls. Reel likes, comments and shares depend on controls available in the originating feed or profile. Search availability and ranking depend on Instagram’s mobile web interface. The app has no push service. File choice depends on Instagram Web and the system picker. Camera capture requires physical-device testing. Calls, third-party login flows and embedded frames have limited support.

Read [research](RESEARCH.md), the [security audit](SECURITY_AUDIT.md), the [test report](TEST_REPORT.md) and [maintenance guide](MAINTENANCE.md). Distragram is independent of Instagram and Meta. The MIT license covers this repository’s code and icon. Instagram’s website and user content belong to their respective owners.
