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

## Version 3.0 · build 4

The iPhone 17 simulator tests exercise the production playback bridge with a locally generated 14-second H.264 clip and AAC tone. The native control path unmuted the video, advanced playback, paused, muted, and sought in both directions. A Web Audio analyser measured a non-silent signal. The owner separately confirmed audible playback on the physical phone. The individual hardware volume-up transition at different starting levels was not instrumented.

Two additional simulator UI checks used a local synthetic inbox and video. Actual taps toggled the controls, played and paused the Reel, muted and unmuted it, skipped within it and dismissed it. Dragging the slider changed its value in both directions. Dragging the edge button docked it on the opposite side; tapping the moved button opened profile switching. The tester entered a nickname, added a profile and switched back to Main profile. These checks exposed a menu/drag gesture conflict and a keyboard focus issue with the smaller profile sheet. Both flows passed after correction.

The checked-in suite includes coverage for persistent profile selection and separate WebKit store identifiers, sponsored headers, Follow buttons, an unlabeled structural header containing an ad marker and a legitimate caption containing the same word. Live ad recognition depends on Instagram’s markup. The Home regressions exercise notification, inbox, search, profile and Following origins, icon-only tabs, and history-only navigation. They verify that navigation requests the canonical Home page once. Instagram’s authenticated rendering of the corrected header still needs an on-device check.

The Mac renewal launcher detected the paired physical iPhone, signed the Release build, installed the update in place and launched it. The device inventory reported version 3.0.0, build 4. This exercises renewal over a valid installation. A seven-day expiration cycle was not simulated.

## Version 3.0 · build 5

The owner reported a crash when adding a post or story. The previous project omitted privacy purpose strings for camera, microphone and photo selection. The release bundle now contains all three. A device query scoped to Distragram returned zero crash reports, so the observed crash could not be attributed conclusively. A WebKit fixture verified that a composer with a video preview, file input and editing canvas stays interactive under Reel filtering. All 18 checked-in tests passed on the iPhone 17 simulator. The renewal launcher installed and launched version 3.0.0 build 5 on the physical phone. Camera recording, Instagram’s account-specific editor and publication to Instagram require manual acceptance. No media was published by the tests.

A separate simulator UI test opened the real iOS Photo Library from a WebKit file input, selected a generated image, confirmed Done, read the returned file and decoded and drew it into a local editing canvas. The test passed. This covered the picker-to-editor handoff without an Instagram account.

## Version 3.0.1 · build 6

A synthetic header Create link pointing at / reproduced the reported refresh with the build 5 filter: the page’s click handler never opened its file input and Distragram requested Home. Build 6 requires a positively identified Home control and leaves history-only root transitions to Instagram. The same regression then passed. All 19 checked-in tests passed on the iPhone 17 simulator, including explicit Home taps across tabs. The paired iPhone received the signed in-place update. The particular signed-in Instagram layout still requires owner confirmation.

An additional simulator UI run tapped the top-right plus in a local reproduction, opened Photo Library, selected a generated photo, confirmed Done, and verified the image was decoded into an editing canvas. No post or story was shared.

## Version 3.0.2 · build 7

The signed-in mobile website drew the top-right plus as a link labelled Home. A device probe confirmed the control’s position beside Notifications. The regression fixture exercises both that plus and the real bottom Home tab and verifies that they request different actions.

A signed diagnostic build opened Instagram’s desktop Create control using the selected profile’s existing website data store on the paired iPhone. Instagram displayed its post editor. The check stopped before choosing media. The Story option hands off to the official Instagram app and requires it to be installed. The create gesture starts at the left edge of Home. Back is available in the Distragram edge menu.

## Version 3.2.0 · build 10

The Mac companion reuses instagrapi 3.2.19 for photo and video Stories. The iPhone confirms the companion's current Instagram username and checks its ephemeral TLS certificate against the pin in the pairing code. An operation ID prevents replaying the same draft while that companion instance is running.

The offline companion suite exercises HTTPS upload, account matching, authorization, MIME validation, and duplicate requests. A separate check ran the production Swift networking client against the Mac companion with a synthetic payload and fake publisher. It validated a returned Story ID and rejection of the wrong certificate pin. Live Instagram sign-in and Story publication remain user acceptance checks. No real Instagram account was used for the 3.2.0 publishing tests.
