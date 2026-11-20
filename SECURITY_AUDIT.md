# Security audit · 20 November 2026

## Source and scope

Public repositories were shallow-cloned without submodules or repository hooks into a temporary review directory. Static inspection covered representative navigation and content-filter implementations, manifests, package declarations and license availability for selection. None of these repositories, their scripts, binaries, build settings, tests or dependencies were executed or incorporated. This was candidate triage, not a complete audit of each rejected repository or its transitive packages.

| Repository | Exact reviewed HEAD |
|---|---|
| GeckoKing9/insta-safari | d8ef41fa0080558370afe4972ce1c9ba2287313f |
| blobspire/insta-filter | 67b7cccd2e6e5d12e750c0f867368a6f0a801b98 |
| Guillaume351/No-Reel-For-Instagram-Safari | 1a5ed494c94fba6b8080cf7314994f64642e5e0a |
| Jonas621/InstaReelBlocker | 51023c9f1ac30ae26b06f46bf811c3a41b09032d |
| twohertz/instagram-dm-only-for-ios-anti-doom-scrolling | d14b1fab6daf72c40a1ab8b0847c58537d54f4f3 |

No third-party runtime libraries, package resolution, shell build phases, remote filter updates or reused source. Apple SwiftUI, Foundation, UIKit, WebKit and XCTest are supplied by the platform. There is no third-party version or vulnerability database entry to pin. Device and SDK updates supply Apple security fixes. Candidate issues included automatic script update metadata, call compatibility overrides, and logging complete URLs. These features are absent from the app.

## Data flows

The official page receives the user’s login and 2FA directly over HTTPS. The wrapper has no credential input, password-field access, cookie enumeration, token storage, analytics SDK or logging calls. Main profile uses WebKit’s original persistent store. Every added profile uses a separate persistent store identified by a locally generated UUID. The selected store is used by the main page, the Reel resolver and the single-source player. Local preferences hold profile nicknames, store identifiers, selected profile and menu position. Clearing a profile removes site data only from its store. Server-side logout is available through Instagram. The UI covers the page when inactive. Device screenshots and OS-level diagnostics remain under system control.

The main-frame filter runs in WebKit’s isolated client content world on explicit Instagram web hosts. It inspects navigation links, article header labels and video structure. A narrow message channel accepts named actions, Reel identifiers, and a media URL for the selected item. The source must be tied to matching page metadata or the selected article’s timestamp link. Native code validates the HTTPS destination and holds the signed media URL transiently in memory. A local document loads it directly in WebKit with page scripts disabled and a content security policy permitting media only on approved domains. No URL is sent to a proxy, AI service or developer server.

Expected top-level hosts are instagram.com, www.instagram.com and m.instagram.com, plus accountscenter.instagram.com and accountscenter.facebook.com for account management. The isolated video accepts HTTPS media on instagram.com, cdninstagram.com, fbcdn.net and their subdomains. These are policy entries, not a verified exhaustive traffic inventory. Instagram’s own web page loads scripts, media, requests and messaging connections under its own control. Main-frame navigation rules do not filter all network requests. Meta describes real-time web messaging in its [engineering overview](https://engineering.fb.com/2022/07/26/web/launching-instagram-messaging-on-desktop/). Unrecognized automatic top-level redirects are canceled. A user-tapped external HTTPS link requires confirmation. The OS may dispatch an associated link to its registered app.

## Residual risks and independent checks

Instagram sees and may track ordinary web activity. WebKit caches site data. No tracker-free claim applies to Meta’s code. Exact authentication domains, federated or framed challenges, uploads, signed media expiry, translations, DOM ownership, and coverage of every overlay require account testing. The selected-item policy favors refusing playback when identity is unclear. The app cannot prevent browsing through other apps. Apple and Meta remain trusted parties.

1. Enable iPhone Settings → Privacy & Security → App Privacy Report. Start a fresh observation window, launch Distragram, and exercise login, stories, a group chat and a Reel separately.
2. Inspect Distragram’s App Network Activity and Website Network Activity. Compare domains per operation. Start with an empty session and use a dedicated test account if available. Reports may aggregate domains and omit request-level detail.
3. On a test device inspect CPU/memory with Instruments; inspect source for logging, new URL endpoints, package declarations, signing entitlements and project build phases. Do not export chat bodies, signed URLs, cookies, screenshots or login traces into issues.
4. Use More → Clear login and site data, terminate and relaunch. Confirm Instagram asks for login. Logout on Instagram first if server-side session revocation is desired.

## Version 0.2 playback and search

A visible video in an identified Reel viewer can now stay inside its original authenticated Instagram document. Distragram requires one video crossing the viewport center and promotes that element into a manual WebKit popover. This path supports page-bound media without passing its URL to native code. While pinned, the filter blocks navigation gestures, pauses other media and detects element removal or source replacement. Geometry and markup remain assumptions. The isolated document described above remains a fallback for verified HTTPS metadata. Instagram still owns the underlying media pipeline.

The exact /explore/search/ route now loads Instagram’s signed-in search. Instagram receives the query through its own field. The local filter checks whether that field is populated and reveals matching profile links. No private search API or new network destination is used.


## Version 3.0 changes

Playback.js runs in the isolated client world and reports media position, seekable range, duration, pause and mute state to SwiftUI. The app observes system output-volume changes during Reel playback and uses the playback audio-session category. Reel playback requires no microphone access. Audio metering exists only in simulator tests. The renewal launcher runs the local Xcode toolchain and existing install script. Signing credentials remain in Apple’s account and keychain systems.

## Media creation

The installed bundle declares camera, microphone and photo-library purpose strings. They allow iOS to present an explanation if access is requested. Distragram delegates file choice to WebKit’s system picker. It has no media harvesting code, broad library enumeration, custom upload endpoint or private posting API. Web media-capture requests receive the normal user prompt only for an HTTPS Instagram main frame in the active browsing view. Capture requests from Reel-only views and embedded frames are denied. Sharing still takes place inside Instagram.
