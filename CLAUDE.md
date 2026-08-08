# CLAUDE.md

Guidance for coding assistants working in JNTUH Connect iOS.

## Priority and structure

Student results are the primary feature. This is a SwiftUI/Observation app with no third-party runtime dependencies.

- App lifecycle/navigation/notifications: `JntuhConnect/App/`
- Domain and minimized persistence: `JntuhConnect/Domain/`
- Feature views/stores: `JntuhConnect/Features/`
- Networking: `JntuhConnect/Networking/`
- Shared UI: `JntuhConnect/Design/`
- Project source: `project.yml` (regenerate with XcodeGen)

Read `architecture.md` before cross-cutting changes.

## Setup and validation

```bash
cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig
xcodegen generate
plutil -lint JntuhConnect/Resources/Info.plist
plutil -lint JntuhConnect/Resources/PrivacyInfo.xcprivacy
xcodebuild -project JntuhConnect.xcodeproj -scheme JntuhConnect -destination 'generic/platform=iOS Simulator' build CODE_SIGNING_ALLOWED=NO
```

Use an installed simulator name for unit/UI tests. Live API tests are opt-in with `RUN_LIVE_API_TESTS=1`.

## Invariants

- `project.yml` is authoritative for project settings/version/targets.
- `APIClient` remains actor-isolated; UI state belongs in observable stores/main actor.
- Endpoint construction stays centralized.
- Handle 202 pending, rate limits, offline, timeout, decoding, cancellation, and stale responses.
- Full results and APNs tokens are not persisted.
- Public mobile gateway values embedded in the app are not secrets.
- Notification disclosure, permission, device/token sync, backend subscriptions, routing, privacy docs, and tests change together.
- Preserve iPhone/iPad, Dynamic Type, VoiceOver, dark mode, and multi-scene behavior.
- Validate external links/notification destinations.

## Privacy and releases

Before data/permission/notification changes, read `SECURITY.md`, `PRIVACY.md`, and `APP_STORE_COMPLIANCE.md`. Update privacy manifest, public/in-app policy, App Store answers, and tests together.

Do not commit `Config/Secrets.xcconfig`, signing material, APNs provider keys, App Store keys, xcuserdata, DerivedData, test artifacts, or real student data.

## Dirty worktree

Existing notification, RootView, UI-test, and `PRIVACY.md` changes belong to the user. Do not overwrite or reformat them while doing unrelated work.

Update README/architecture/contributing/deployment/security/runbook/status docs when behavior changes.
