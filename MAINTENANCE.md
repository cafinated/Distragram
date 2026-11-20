# Maintaining the filter

Edit Distragram/Rules.json for host names, collection words and exact suggestion labels. Policy.swift handles full navigations. Filter.js mirrors URL classification for in-page links and handles DOM-only transitions. Keep both classifiers in step. Browser.swift pins a Reel sheet to one code, validates messages, and builds the single-source player. Update its CSP when changing allowed media domains.

When a shared Reel stops working, check with a dedicated test account whether it has an actual permalink, opens in a dialog without navigation, provides matching Open Graph metadata, or exposes only a blob URL. Reproduce the shape with invented identifiers in Tests/DistragramTests.swift. Keep captions, private media URLs and chat contents out of fixtures. Do not broaden a selector to accept the first visible video.

Run the Distragram scheme tests in Xcode with Command-U and an iPhone simulator. Then run the authenticated acceptance checklist in TEST_REPORT.md. Check the supported iOS release and both appearances before deploying an update. Instruments’ Allocations, Time Profiler and Energy Log can measure ten minutes in a busy DM conversation and repeated opens/closes against the same session in Safari. Compare on the same device, brightness and network.

Review every new dependency, build phase and outbound origin before adding it. Ship filter changes with a reviewed app build. Retain the previous source revision for rollback and reinstall over the existing bundle.
