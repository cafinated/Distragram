# Verification record · 20 November 2026

Xcode 27.2 (27B52), Apple silicon Mac, iOS 27.2 SDK. Xcode compiled the simulator app, hosted XCTest bundle, and iPhone Release build. The Release app was signed with a Personal Team and passed codesign verification. Bundle inspection found both Filter.js and Rules.json. Project property-list, JavaScript syntax, and installer shell syntax checks passed. Physical device detected as iPhone 17 on iOS 26.6.1. No account credentials used in automation.

## Automated coverage

Tests/DistragramTests.swift covers URL classification and local WebKit fixtures with networking restricted by fixture CSP. Run in Xcode with Command-U on an iPhone simulator. Tests distinguish home suggestion labels from captions, restore recycled articles, intercept repeated DM Reel links, handle ambiguous overlays, preserve ordinary chat videos and stories, check history-relative clicks, accept matching media metadata and reject foreign or mismatched sources. The initial device install attempt was refused because Developer Mode was disabled.

## Physical and authenticated acceptance checklist

Use an account you control. Open a known DM, note the exact content and scroll position, and compare the selected Reel with the sender’s preview. Do not post private screenshots or URLs.

| Exercise | Acceptance condition | Status |
|---|---|---|
| Instagram login, 2FA, restart, account switch, settings and logout | Official login succeeds, session survives restart, clearing site data removes all accounts | Manual |
| Feed, followed posts, videos, carousels, stories and shared-story Reels | Normal scroll, horizontal paging and story taps work | Manual |
| DMs and group chats | Send and receive text, photo, video and link; verify keyboard, focus and back navigation | Manual |
| Private and public Reels from chat, profile and feed | Correct single video plays. Repeat open/close ten times. Returning preserves the originating thread/profile. Blob-only or ambiguous content should show unavailable. | Manual |
| Finish a Reel; swipe in both directions; use keyboard arrows | No next Reel, overlay recommendation, or new audio stream. Replay remains possible. | Manual |
| Explore and Reels via links, page history and redirects | Collection views stay inaccessible; gestures elsewhere still work | Partial fixture coverage |
| Search, profiles, follow/unfollow, likes, comments, saves, sharing and activity | Test by exact handle; verify each interaction on Instagram Web | Manual |
| New post/story, file/photo picker and external links | Exercise only supported creation flows, check permission prompts at point of use and explicit external confirmation | Manual |
| Airplane mode, reconnection, background, dark/light theme | Retry restores the destination, UI is legible, inactive preview is covered | Manual |
| Long conversation, CPU, peak memory, battery and privacy report | Compare ten minutes in chat and repeated Reel opens with Safari; review per-domain network activity | Unmeasured |
| Deep links and native OS notifications | No URL handler or push entitlement registered. External links into the app and native push notifications are unsupported. | Source inspection |

The Following route, exact suggestion headers and dialog recognition depend on Instagram’s current markup and language. No live-account or production traffic verification is implied by a fixture pass.

## Executed results

All 9 XCTest cases passed on the iPhone 17 simulator running iOS 27.2, with zero failures in 12.6 seconds. The signed Release build installed successfully on the physical iPhone 17 after Developer Mode was enabled. The first remote launch was denied by iOS pending developer trust. The owner confirmed the app icon is present. Authenticated playback and first interactive use await owner feedback.

## Version 0.2 regression results

All 11 XCTest cases passed on the iPhone 17 simulator. A locally generated half-second MP4 was loaded through a page-owned blob URL in a synthetic DM Reel dialog without a permalink and with another video in the DOM. The selected video reached its end, its neighbor stayed paused, a swipe was canceled and removing the selected element signaled interruption. The search fixture revealed a matching profile link and withheld AI, hashtag and Reel links. The tab fixture verified removal of the surrounding Reel slot and the presence of two remaining slots. The signed Release update installed and launched on the physical iPhone 17. Live private Reel playback, actual search results and spacing in Instagram’s current mobile navigation still need owner verification.
