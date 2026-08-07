import Foundation
import Testing
@testable import JntuhConnect

@MainActor
struct NotificationManagerTests {
    @Test func routesValidatedStudentNotificationToAcademicResult() throws {
        let defaults = try #require(UserDefaults(suiteName: "NotificationManagerTests.student"))
        defaults.removePersistentDomain(forName: "NotificationManagerTests.student")
        let manager = NotificationManager(defaults: defaults)

        manager.handleNotification(
            destination: "student-result",
            rollNumber: "20j21a0101"
        )

        #expect(manager.consumePendingRoute() == .student(RollNumber("20J21A0101")))
        #expect(manager.consumePendingRoute() == nil)
    }

    @Test func rejectsMalformedRollAndFallsBackToUpdates() throws {
        let defaults = try #require(UserDefaults(suiteName: "NotificationManagerTests.invalid"))
        defaults.removePersistentDomain(forName: "NotificationManagerTests.invalid")
        let manager = NotificationManager(defaults: defaults)

        manager.handleNotification(
            destination: "student-result",
            rollNumber: "../../unsafe"
        )

        #expect(manager.consumePendingRoute() == .updates)
    }

    @Test func deviceIdentifierPersistsAcrossManagerInstances() throws {
        let suite = "NotificationManagerTests.persistence"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)

        _ = NotificationManager(defaults: defaults)
        let firstID = try #require(defaults.string(forKey: "notificationDeviceID"))
        _ = NotificationManager(defaults: defaults)

        #expect(defaults.string(forKey: "notificationDeviceID") == firstID)
        #expect(UUID(uuidString: firstID) != nil)
    }

    @Test func searchedRollIsNotSavedBeforeNotificationOptIn() async throws {
        let suite = "NotificationManagerTests.rollSubscription"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        let manager = NotificationManager(defaults: defaults)

        await manager.subscribeToResultNotifications(
            rollNumber: RollNumber("20J21A0101")
        )

        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == nil)
        #expect(!manager.hasResultSubscriptions)
    }

    @Test func searchedRollIsSavedAfterExplicitNotificationOptIn() async throws {
        let suite = "NotificationManagerTests.optedInRollSubscription"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "notificationResultUpdatesEnabled")
        let manager = NotificationManager(defaults: defaults)

        await manager.subscribeToResultNotifications(
            rollNumber: RollNumber("20J21A0101")
        )

        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == ["20J21A0101"])
        #expect(manager.hasResultSubscriptions)
        #expect(manager.resultUpdatesEnabled)
    }

    @Test func upgradeClearsRollsCollectedBeforeExplicitOptIn() throws {
        let suite = "NotificationManagerTests.implicitSubscriptionMigration"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(["20J21A0101"], forKey: "notificationSubscribedRolls")

        let manager = NotificationManager(defaults: defaults)

        #expect(!manager.resultUpdatesEnabled)
        #expect(!manager.hasResultSubscriptions)
        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == nil)
    }

    @Test func latestNotificationRouteWinsAndCanBeRestored() throws {
        let defaults = try #require(UserDefaults(suiteName: "NotificationManagerTests.routes"))
        defaults.removePersistentDomain(forName: "NotificationManagerTests.routes")
        let manager = NotificationManager(defaults: defaults)

        manager.handleNotification(destination: "updates", rollNumber: nil)
        manager.handleNotification(
            destination: "student-result",
            rollNumber: "18E51A0479"
        )

        let route = try #require(manager.consumePendingRoute())
        #expect(route == .student(RollNumber("18E51A0479")))
        manager.restorePendingRoute(route)
        #expect(manager.consumePendingRoute() == route)
    }
}

struct NotificationEndpointTests {
    @Test func notificationEndpointsMatchBackendContract() throws {
        let base = URL(string: "https://example.test/api/")!
        let deviceID = UUID(uuidString: "550e8400-e29b-41d4-a716-446655440000")!

        #expect(try Endpoint.pushDevice().url(relativeTo: base).path == "/api/push-devices")
        #expect(try Endpoint.resultSubscriptions().url(relativeTo: base).path == "/api/result-subscriptions")
        #expect(
            try Endpoint.resultSubscriptions(deviceID: deviceID)
                .url(relativeTo: base)
                .query == "deviceId=550e8400-e29b-41d4-a716-446655440000"
        )
    }

    @Test func writeRequestIncludesMethodJSONAndAPIKey() throws {
        let body = Data(#"{"deviceToken":"abc"}"#.utf8)
        let request = APIRequestFactory.makeRequest(
            url: URL(string: "https://example.test/api/push-devices")!,
            apiKey: "public-client-key",
            method: .put,
            body: body
        )

        #expect(request.httpMethod == "PUT")
        #expect(request.httpBody == body)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Api-Key") == "public-client-key")
    }
}
