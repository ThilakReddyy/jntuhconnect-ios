# Contributing to JNTUH Connect iOS

## Prerequisites

- macOS with an Xcode version supporting the project settings/SDK.
- XcodeGen.
- An iOS 18+ simulator or device.

## Setup

```bash
git clone https://github.com/ThilakReddyy/jntuhconnect-ios.git
cd jntuhconnect-ios
brew install xcodegen
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
xcodegen generate
open JntuhConnect.xcodeproj
```

Set the public `JNTUH_API_KEY` value locally. `Config/Secrets.xcconfig` is ignored. Never put backend admin/provider/cloud/signing secrets in the app.

## Architecture rules

- Keep endpoint construction and request headers in `Networking/`.
- Keep asynchronous feature state in focused `@Observable` stores.
- Views render state and emit intent; they should not create URLSession requests directly.
- Use `Sendable` domain models and preserve actor/main-actor isolation.
- Keep full academic payloads in memory; privacy review is required before persistence expands.
- Change `project.yml` first for target/build/source changes, then regenerate the project.
- Preserve iPhone/iPad, Dynamic Type, VoiceOver, keyboard/focus, and dark-mode behavior.

Read `architecture.md`, `SECURITY.md`, `PRIVACY.md`, and `APP_STORE_COMPLIANCE.md` for sensitive changes.

## Validation

Regenerate and inspect the project after project configuration changes:

```bash
xcodegen generate
plutil -lint JntuhConnect/Resources/Info.plist
plutil -lint JntuhConnect/Resources/PrivacyInfo.xcprivacy
```

Run unit tests:

```bash
xcodebuild \
  -project JntuhConnect.xcodeproj \
  -scheme JntuhConnect \
  -destination 'platform=iOS Simulator,name=<installed simulator>' \
  -only-testing:JntuhConnectTests \
  test CODE_SIGNING_ALLOWED=NO
```

Run UI tests for navigation, adaptive layout, notifications, accessibility, privacy, or end-to-end changes by removing the `-only-testing` restriction or selecting the relevant UI test target.

`RUN_LIVE_API_TESTS=1` enables opt-in live integration behavior. Do not make ordinary unit tests depend on production services.

## Testing expectations

- Endpoint/query and response-decoding tests for API changes.
- Store/state tests for loading, pending, stale/cancelled, empty, and error behavior.
- Notification tests for opt-in, device/token sync, clear/disable, and cold/warm/foreground navigation.
- UI tests on representative iPhone and iPad layouts for user-facing changes.
- Synthetic hall-ticket/result data only.

## Privacy and release impact

When data collection, persistence, notifications, external links, or permissions change, update in the same pull request:

- `PrivacyInfo.xcprivacy`
- `PRIVACY.md`
- In-app privacy text
- `APP_STORE_COMPLIANCE.md`
- App Store privacy answers/release notes as applicable
- Tests

## Pull requests

1. Branch from current `main`.
2. Preserve unrelated local work and ignored configuration.
3. Regenerate only when project inputs changed and review generated diff.
4. Run relevant unit/UI tests and plist validation.
5. Explain API, concurrency, persistence, privacy, notification, accessibility, and App Store impact.
6. Do not commit xcuserdata, DerivedData, xcresult bundles, screenshots with real data, or credentials.

Contributions are licensed under GPL-3.0.
