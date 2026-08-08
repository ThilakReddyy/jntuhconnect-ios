# iOS Deployment Guide

## Release model

This repository does not currently contain a GitHub Actions release workflow. App Store builds are prepared through Xcode/XcodeGen, signed with the configured Apple team/profile, archived, validated, and uploaded through Xcode Organizer or another approved App Store Connect tool.

## Source of truth

Release values live in `project.yml`:

- Bundle ID: `com.dhethi.jntuhconnect.ios`
- Deployment target: iOS 18.0
- Swift: 6.0
- Marketing version: 1.0.3
- Build number: 4
- Development team and entitlements path

Increment the build number for every App Store upload and update the marketing version for a user-visible release. Then regenerate:

```bash
xcodegen generate
```

Review the generated project diff before committing it.

## Configuration and signing

Create `Config/Secrets.xcconfig` from the example and set the public API gateway value. It is embedded in the app and is not a privileged secret.

Privileged material belongs in Keychain/Xcode/App Store Connect/CI secret storage:

- Apple distribution certificates/private keys.
- App Store Connect API keys.
- Provisioning profiles.
- APNs provider `.p8` keys (used by the backend, never the client).

Enable Push Notifications for the App ID. Confirm the archive's signed entitlements use the production APNs environment appropriate to distribution; do not rely only on the source entitlement text.

## Pre-release validation

```bash
xcodegen generate
plutil -lint JntuhConnect/Resources/Info.plist
plutil -lint JntuhConnect/Resources/PrivacyInfo.xcprivacy
xcodebuild \
  -project JntuhConnect.xcodeproj \
  -scheme JntuhConnect \
  -destination 'generic/platform=iOS Simulator' \
  build CODE_SIGNING_ALLOWED=NO
```

Run unit/UI tests on installed iPhone and iPad simulator destinations. Also verify:

- Production backend results, pending, rate-limit, and failure states.
- Calendars, syllabus, jobs, updates, and external-link safety.
- Notification disclosure, permission, token registration, per-roll subscriptions, foreground display, and cold/warm navigation on a physical device.
- Recent data clear/removal behavior.
- VoiceOver, Dynamic Type, light/dark, orientation, and iPad windows.
- Privacy policy/support URLs are publicly reachable.
- `APP_STORE_COMPLIANCE.md` checklist and App Store privacy answers match the release.

## Archive and upload

1. Select the JNTUH Connect scheme and a generic iOS device.
2. Confirm Release configuration, version/build, signing team, bundle ID, and capabilities.
3. Product → Archive.
4. Validate the archive in Organizer.
5. Inspect signed entitlements and privacy warnings.
6. Upload to App Store Connect.
7. Complete export-compliance, privacy, age/content, review notes, screenshots, and release metadata.
8. Distribute to TestFlight first and exercise the production backend/APNs path before submission.

The app declares no non-exempt encryption in Info.plist. Re-evaluate that declaration if networking/cryptography changes.

## Review notes

Explain that JNTUH Connect is an independent student utility, requires no account/purchases, and requests notification permission only after an in-app disclosure/opt-in. Keep backend result/content/job/notification services available during review.

## Rollback

App Store builds cannot be replaced with the same build number. Stop a phased release where possible and submit a corrected higher build. Source rollback should use a reviewed Git revert, followed by regenerated project files, full validation, and a new build number.

## Related documents

- `APP_STORE_COMPLIANCE.md`
- `PRIVACY.md`
- `SECURITY.md`
- `RUNBOOK.md`
