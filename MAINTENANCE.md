# Maintaining the filter

Edit Distragram/Rules.json for host names, collection words and exact suggestion labels. Policy.swift handles full navigations. Filter.js mirrors URL classification for in-page links and handles DOM-only transitions. Keep both classifiers in step. Browser.swift pins a Reel sheet to one code, validates messages, and builds the single-source player. Update its CSP when changing allowed media domains.

When a shared Reel stops working, check with a dedicated test account whether it has an actual permalink, opens in a dialog without navigation, provides matching Open Graph metadata, or exposes only a blob URL. Reproduce the shape with invented identifiers in Tests/DistragramTests.swift. Keep captions, private media URLs and chat contents out of fixtures. Do not broaden a selector to accept the first visible video.

Run the Distragram scheme tests in Xcode with Command-U and an iPhone simulator. Then run the authenticated acceptance checklist in TEST_REPORT.md. Check the supported iOS release and both appearances before deploying an update. Instruments’ Allocations, Time Profiler and Energy Log can measure ten minutes in a busy DM conversation and repeated opens/closes against the same session in Safari. Compare on the same device, brightness and network.

Review every new dependency, build phase and outbound origin before adding it. Ship filter changes with a reviewed app build. Retain the previous source revision for rollback and reinstall over the existing bundle.

## Version 3 playback, profiles and ads

Playback.js is shared by the pinned page video and the single-source fallback. The SwiftUI controls send actions to WebKit’s isolated client world. Test real play/pause, mute/unmute, a dragged seek in both directions, a volume increase, and closing at the end. The simulator fixture includes a 440 Hz tone. The audio regression samples the decoded Web Audio signal, while a physical listening check also exercises the speaker, Bluetooth route and hardware buttons.

Profile nicknames and the selected UUID are local preferences. Main profile must keep the default WebKit store when updating an older installation. Each other profile’s UUID identifies its persistent web data store. Pass it to every child player and clear only the selected store.

Put translated sponsored, suggestion and author Follow labels in Rules.json. Verify an ad beside a normal post containing the same word in a caption. Test virtualized rows and a second mutation after a card has been hidden.

Home and Create can share the same link destination. Require a Home label on the actual interactive control before intercepting a tap. Preserve page state on history-only transitions to the root URL. A composer may already be open in the same document.
