# Selection record · 20 November 2026

Selected path C. Use Instagram’s official web client in a native SwiftUI shell and isolate a selected Reel in a one-video document. Source inspection and maintainer reports identified a substantive gap. A DM viewer can replace its contents without changing the URL. Hiding navigation buttons or blocking one gesture provides insufficient control over which media a player will play next.

## Implementations inspected

Stars and open issue/PR counts are GitHub API snapshots, not security ratings. All five repositories had zero open items at inspection. Dates are from the downloaded HEAD commits. The audit lists the full revisions.

| Candidate | Last commit, stars, license | Implementation and decision |
|---|---|---|
| [GeckoKing9/insta-safari](https://github.com/GeckoKing9/insta-safari) | Nov 9, 0, MIT | Strongest gesture fixture suite. Pins scrolling ancestors and allows sent Reels. Includes remote userscript update metadata, optional call-gate changes and a Playwright development harness. Its active viewer still belongs to Instagram. |
| [blobspire/insta-filter](https://github.com/blobspire/insta-filter) | Nov 16, 0, MIT | Local userscript, dependency-free package manifest and documented on-device observations. Following redirect and geometry-based overlay detection are useful findings. A URL flag disables filtering and some swipe directions intentionally remain available. |
| [No Reel for Instagram](https://github.com/Guillaume351/No-Reel-For-Instagram-Safari) | Nov 10, 2, no license identified | Manifest scopes a storage-enabled Safari extension to three Instagram hosts. Hides home Reel posts, including wanted content. Public listing documents a regression where a shared Reel hid a story. No source reused. [App Store](https://apps.apple.com/us/app/no-reel-for-instagram/id6752605548) |
| [InstaReelBlocker](https://github.com/Jonas621/InstaReelBlocker) | Mar 31, 0, no license identified | Small native wrapper. Its path prefix test catches plural individual Reel links. Hiding feed tiles does not isolate a direct Reel viewer. |
| [Instagram DM only](https://github.com/twohertz/instagram-dm-only-for-ios-anti-doom-scrolling) | Sep 20, 0, MIT | Coherent inbox-only SwiftUI navigation. Its cookie inspection and public navigation URL logging conflict with this brief. Its exclusions cover legitimate social features. |
| [Stillfeed](https://stillfeed.pro/) | Vendor product, iOS build provenance unverified | Existing low-effort option. Vendor describes Following, filtering and a free core. We could not establish an auditable iOS build or verify private Reel isolation. [Feature terms](https://stillfeed.pro/terms/) |

Additional leads included [Clean Instagram](https://github.com/legrandtheo/clean_instagram), an iOS userscript with a home scrolling limit, and [a sideloading discussion](https://www.reddit.com/r/sideloaded/comments/1hf9auc/) reporting that direct Reels can still lead into infinite scrolling. Community accounts guided test design. They do not establish compatibility with a particular Instagram rollout. No patched Instagram binary was included or executed.

## Architecture trade-offs

| Option | Authentication and coverage | Restrictions, maintenance and installation |
|---|---|---|
| Safari extension | Safari’s existing login and web features. App Store versions simplify installation. | Appropriate for DOM filtering, but requires website access. A self-built extension still needs signing. Gesture heuristics depend on viewer changes. |
| Home Screen web app | Instagram controls the origin and web features. Web Push depends on site support. | A personal shortcut cannot install our own persistent same-origin filter. Self-hosting a page does not grant access to Instagram’s DOM. [WebKit](https://webkit.org/blog/13878/) |
| Native WKWebView | Instagram login and ordinary web features in an app-specific cookie store. Embedded login or challenges may differ from Safari. In-app activity only. | Native shell can keep the original chat alive and isolate a video. Uses Apple frameworks, local rules and periodic signing. Extra view creation has a transient memory cost. |
| Patched client / private API | Wider potential native coverage, including notifications. | Unverified binaries or private API maintenance introduce account and provenance risk. Excluded. |

No comparative battery or current authenticated compatibility measurements were available. The native choice rests on the single-item boundary, local source control and the owner’s willingness to re-sign weekly.
