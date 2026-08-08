# iOS Operations Runbook

## Quick triage

Capture app version/build, iOS version, device type, network state, affected feature, notification permission, and sanitized console output. Determine whether the issue affects all users, one backend feature, App Store builds only, or a local development configuration.

Never request a user's full result payload, API header, APNs token, or signing material.

## Project does not generate or build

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

Check Xcode/XcodeGen compatibility, `project.yml` syntax, tracked generated-project drift, missing `Config/Secrets.xcconfig`, the first Swift concurrency/compiler error, and installed simulator runtimes.

## App reports missing API configuration

- Confirm `Config/Secrets.xcconfig` exists and defines `JNTUH_API_KEY`.
- Regenerate the project if project configuration changed.
- Inspect built Info.plist for non-empty `JNTUHAPIKey` without printing it publicly.
- Remember that configuration is embedded at build time.

## Results stay pending or fail

- `APIError.pending` corresponds to backend 202 queued work; retry after the backend worker processes it.
- Offline/timed-out states should map to their dedicated UI.
- Repeated pending requires backend worker/RabbitMQ/PostgreSQL/JNTUH investigation.
- Decoding errors indicate endpoint/model drift; compare a redacted payload with domain Codable models and tests.
- Rate-limit errors should respect backend retry guidance.

## Recent data is wrong or will not clear

Recent student summaries and document shortcuts use UserDefaults; full results should not be persisted. Verify suite/key names, eight-student/two-document bounds, document expiry, and clear controls. Clearing saved data must also remove backend hall-ticket notification subscriptions where enabled.

## Notifications do not arrive

Check:

1. Explicit result-update opt-in and iOS authorization status.
2. Push Notifications capability/provisioning and production APNs entitlement.
3. UIApplication remote registration callback and token receipt.
4. Backend device registration for the stable random installation ID.
5. Per-roll subscriptions after searches and token resynchronization.
6. Backend APNs credentials/environment and invalid-token cleanup.
7. Focus/notification settings on the device.

Test APNs on a physical device; simulators are insufficient for the complete production path.

## Notification opens the wrong destination

- Reproduce cold, warm, and foreground handling separately.
- Inspect redacted payload route type/roll number.
- Verify pending-route queue/consume/restore behavior in `NotificationManager` and `RootView`.
- Run notification manager and UI routing tests.
- Reject unknown routes/unsafe links rather than guessing a destination.

## App Store archive/signing failure

- Confirm team, bundle ID, certificate/private key, provisioning profile, and capabilities.
- Increment build number for a new upload.
- Inspect archive signed entitlements, especially `aps-environment`.
- Validate privacy manifest and Info.plist.
- Check App Store Connect agreements/roles and Xcode validation output.

Do not solve signing failures by committing certificates, profiles, API keys, or disabling required capabilities.

## Bad TestFlight/App Store build

Stop phased rollout where possible, revert/fix source, increment build number, regenerate, validate, and upload a corrected build. An uploaded build number cannot be reused.

## Recovery verification

- App launches on supported iPhone/iPad versions and layouts.
- Known result, queued result, offline, timeout, rate-limit, and error states behave.
- Calendars, syllabus, jobs, updates, and safe external links work.
- Recent-data controls and privacy screens match behavior.
- Notification opt-in, registration, subscription, receipt, and navigation work on a physical device.
- Unit/UI tests and plist validation pass.
- App Store privacy/compliance records match the recovered release.
