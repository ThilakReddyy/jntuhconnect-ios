# Security Policy

## Reporting

Use GitHub private vulnerability reporting when available, or contact the repository owner privately through GitHub to establish a secure channel. Do not disclose real result records, hall-ticket subscriptions, APNs tokens, Apple signing data, gateway values, or exploit instructions in a public issue.

## Client security model

An iOS binary and its Info.plist can be inspected. `JNTUH_API_KEY`, the backend URL, bundle identifiers, and User-Agent are public compatibility configuration, not privileged authentication.

- Never embed backend admin keys, AWS/provider/database credentials, APNs provider private keys, or App Store Connect keys.
- Privileged operations must be authorized by the backend.
- Keep `Config/Secrets.xcconfig` ignored even though its current gateway value is public, so configuration does not drift into source.

## Data handling

The app handles hall-ticket numbers, names, branches, marks/grades/credits, a random notification installation ID, APNs token, and subscribed hall-ticket numbers.

- Full result responses and APNs tokens should remain memory-only.
- Persist only the minimized data described in `PRIVACY.md`.
- Do not log tokens, academic records, or complete identifiers through OSLog/crash reports.
- Use privacy interpolation/redaction for operational logs.
- Use synthetic data in tests/screenshots.
- Keep clear-data behavior synchronized with backend subscription removal.

## Networking and links

- Use HTTPS production endpoints and default Apple TLS validation.
- Keep endpoint construction centralized and query values encoded.
- Restrict external navigation/notification links to expected HTTP/HTTPS hosts.
- Preserve ephemeral sessions and bounded timeouts unless a reviewed product/privacy need changes them.
- Treat decoding errors as contract failures, not an excuse to accept arbitrary payloads.

## Notifications

- Request permission only after explicit disclosure and user action.
- Register only the app-generated installation ID, Apple token, and opted-in hall-ticket subscriptions needed for delivery.
- Validate notification routing values before navigation.
- Verify distribution archives contain correct production APNs entitlements.
- APNs provider keys remain in backend secret management, never this project.

## Apple supply chain

- Protect Apple Developer/App Store Connect accounts with MFA and least privilege.
- Restrict distribution certificates, provisioning profiles, and API keys.
- Review generated Xcode project changes against `project.yml`.
- Investigate Xcode/SDK security warnings and App Store privacy validation findings.
- The app has no third-party runtime packages; review any proposed dependency for privacy, signing, maintenance, and supply-chain impact.

## Privacy compliance

Code, `PrivacyInfo.xcprivacy`, `PRIVACY.md`, in-app text, App Store privacy answers, and `APP_STORE_COMPLIANCE.md` must agree. A discrepancy is a release blocker.

If signing/provider credentials are exposed, revoke/rotate them through Apple/backend providers immediately, replace deployment configuration, audit access/releases, and follow Apple key/certificate recovery guidance. Git history cleanup does not replace rotation.
