# JNTUH Connect iOS Architecture

## Purpose

This repository is the native SwiftUI client for JNTUH Connect on iPhone and iPad. It prioritizes student-result lookup and academic interpretation while integrating notifications, content, jobs, privacy controls, and supporting resources.

## System context

```mermaid
flowchart LR
    student[Student] --> views[SwiftUI views]
    views --> stores[Observable feature stores]
    stores --> client[APIClient actor]
    client --> backend[JNTUH FastAPI backend]
    stores --> local[(UserDefaults summaries and preferences)]
    apns[Apple Push Notification service] --> manager[NotificationManager]
    manager --> backend
    manager --> root[Root navigation]
    root --> views
```

The app has no third-party runtime dependencies. It uses SwiftUI, Observation, URLSession, UserNotifications, OSLog, and SFSafariViewController.

## Project generation

`project.yml` is the source of truth for targets, build settings, versions, signing, source paths, and test dependencies. XcodeGen produces `JntuhConnect.xcodeproj`. The generated project is tracked, but structural changes should start in `project.yml` and be regenerated.

`Config/Secrets.example.xcconfig` documents the public mobile gateway input. `Config/Secrets.xcconfig` is ignored and supplies `JNTUH_API_KEY` to Debug and Release. `Info.plist` exposes it as `JNTUHAPIKey` for the API client. The value is embedded in the app and is public, not privileged authorization.

## Source boundaries

- `App/`: app entry point, root navigation/routes, notification application delegate/manager, and app links.
- `Design/`: reusable visual system, loading/error states, cards, and in-app browser.
- `Domain/`: result/content/job models, roll validation, recent-search/document state, and persistence helpers.
- `Features/Home/`: result entry, recent students/documents, and update previews.
- `Features/Results/`: unified academic/all/backlog/credits, contrast, and class flows.
- `Features/Updates/`: paginated notification store and UI.
- `Features/Explore/`: calendars, syllabus, channels, help, and navigation.
- `Features/Careers/`: jobs store, filters, list, and detail UI.
- `Features/Profile/`: appearance, data controls, notification controls, privacy, and app information.
- `Networking/`: endpoint construction, requests, actor client, response interpretation, and errors.
- `Resources/`: assets, Info.plist, privacy manifest, and localized/runtime resources.

## Result flow

```mermaid
sequenceDiagram
    actor Student
    participant View as SwiftUI result view
    participant Store as Observable result store
    participant API as APIClient actor
    participant Backend as FastAPI backend
    participant Recent as RecentSearchStore

    Student->>View: Submit hall-ticket number
    View->>Store: Load result feature
    Store->>API: Fetch endpoint/domain type
    API->>Backend: URLSession request with X-Api-Key
    alt Result available
        Backend-->>API: 200 JSON
        API-->>Store: Decoded Sendable model
        Store-->>View: Success state
        Store->>Recent: Save minimized recent summary
    else Scrape queued
        Backend-->>API: 202 status/message
        API-->>Store: APIError.pending
        Store-->>View: Pending guidance
    else Offline, timeout, rate limit, or contract failure
        Backend-->>API: Error
        API-->>Store: Typed APIError
        Store-->>View: RequestFailure presentation
    end
```

The app never scrapes JNTUH and does not persist full result responses. The backend owns caching, persistence, result refresh, and authoritative mark attempts.

## Networking

`APIClient` is an actor with a production base URL of `https://jntuhresults.dhethi.com/api/`. Its ephemeral URLSession disables URL caching, waitsForConnectivity, and persistent cookies/caches; it sends an Accept header and `JNTUH-Connect-iOS/1.0` User-Agent. `APIRequestFactory` attaches the public gateway header.

`Endpoint` centrally constructs paths/query items and validates notification/job inputs. `HTTPResponseInterpreter` maps status responses into typed pending, rate-limited, HTTP, decoding, timeout, offline, and cancellation behavior.

Tests inject custom base URLs/sessions. Do not add endpoint-specific URL strings to views or stores.

## State and persistence

Feature stores are `@Observable`, generally main-actor UI state holders. They cancel/ignore stale work where needed and expose explicit loading, success, pending, empty, and error states.

UserDefaults stores only minimized convenience data and settings:

- Up to eight recent student summaries.
- Up to two recent document shortcuts with 24-hour expiry.
- Appearance choice.
- Notification opt-in state, random installation ID, and subscribed hall-ticket numbers.

Full result payloads and APNs tokens are not intentionally persisted by the app.

## Notifications

`NotificationAppDelegate` connects UIApplication/APNs callbacks to the main-actor `NotificationManager`. The manager:

1. Presents an explicit disclosure/opt-in before requesting authorization.
2. Registers a stable random device ID and APNs token with the backend.
3. Associates hall-ticket numbers searched after opt-in with that installation.
4. Re-synchronizes subscriptions when the token changes.
5. Routes release notifications to Updates and student-result notifications to the correct result.
6. Removes backend subscriptions when the user disables/clears result updates.

The source entitlement currently declares `aps-environment`; distribution archives must be verified against the production provisioning profile before upload.

## Privacy and external content

The privacy manifest declares linked app-functionality data and UserDefaults required-reason access with tracking disabled. `PRIVACY.md` is the public policy; `APP_STORE_COMPLIANCE.md` maps release claims and App Store answers.

External documents and links must be restricted to expected HTTP/HTTPS destinations and shown through the in-app browser where appropriate.

## Architectural invariants

- `project.yml` drives project structure and version settings.
- API paths/query construction stay in `Endpoint`/request infrastructure.
- Full academic results remain in memory unless a reviewed privacy change says otherwise.
- Any embedded API key is public and cannot authorize admin behavior.
- Stores own async state; views render and send user intent.
- Preserve cancellation/stale-response handling.
- Notification opt-in, APNs registration, backend subscription, privacy text, and tests change together.
- App Store privacy declarations must match actual code and backend data handling.
