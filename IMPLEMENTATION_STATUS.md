# iOS implementation status

This document tracks native iOS feature coverage against the wider JNTUH Connect platform. It describes implemented code, not planned marketing claims.

## Implemented

### Result features

- Hall-ticket validation, recent student summaries, and unified result navigation.
- Consolidated academic results, every published attempt, backlogs, and credits.
- Two-student result contrast.
- Class academic rankings and class backlog views.
- Backend pending, rate-limit, offline, timeout, cancellation, decoding, and server-error states.
- Adaptive result layouts for iPhone/iPad, Dynamic Type, VoiceOver, and dark mode.

### Supporting features

- Paginated result notifications with supported category filtering.
- Academic calendars and syllabus trees with safe in-app document navigation.
- Careers/jobs list, filters, and job detail presentation.
- Channels and native Help Center content.
- Home update previews and recent document shortcuts.
- Profile appearance, privacy, support, local-data controls, and notification settings.

### Notifications

- Native APNs registration and stable random installation identifier.
- Explicit result-update opt-in and permission handling.
- Per-roll subscription synchronization with the backend.
- Token refresh and invalid-subscription cleanup contract.
- Foreground, warm-launch, and cold-launch routing to updates or student results.
- User-facing privacy disclosure and controls to remove backend subscriptions.

### Engineering and release readiness

- SwiftUI lifecycle, Observation-based stores, structured concurrency, and actor-isolated networking.
- Ephemeral URLSession and public API gateway configuration through ignored xcconfig.
- XcodeGen project source, iPhone/iPad targets, privacy manifest, and APNs entitlement.
- Unit, decoding, endpoint, notification, privacy/persistence, live API, and UI test coverage.
- App Store privacy/compliance documentation.

## Remaining platform parity

- Grace-marks eligibility and CMM proof upload/review experience.
- Downloadable watermarked CMM sample.
- Academic Journey, Wrapped, Excel result import, and browser-style print/export experiences.
- In-app MCP education/setup equivalent to the website.
- Any Android/web-only content or experiments not yet promoted to the shared product contract.

New work should be added only as a complete vertical slice: endpoint/domain model, store, native UI states, accessibility, privacy/compliance review, and tests.
