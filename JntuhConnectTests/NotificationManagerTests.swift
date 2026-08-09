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

    @Test func disableClearsLocalStateImmediatelyAndDeletesAfterActiveSync() async throws {
        let suite = "NotificationManagerTests.serialDisable"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "notificationResultUpdatesEnabled")
        defaults.set(["20J21A0101"], forKey: "notificationSubscribedRolls")

        let probe = NotificationMutationProbe()
        NotificationMutationURLProtocol.probe = probe
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotificationMutationURLProtocol.self]
        let client = APIClient(
            baseURL: URL(string: "https://example.test/api/")!,
            session: URLSession(configuration: configuration),
            apiKey: "test-key"
        )
        let manager = NotificationManager(
            client: client,
            defaults: defaults,
            initialPermissionStatus: .allowed
        )

        let syncTask = Task { @MainActor in
            await manager.receivedDeviceToken(Data([0x01, 0x02]))
        }
        for _ in 0..<100 where !probe.hasBlockedSubscriptionRequest {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(probe.hasBlockedSubscriptionRequest)

        let disableTask = Task { @MainActor in
            await manager.disableResultUpdates()
        }
        try await Task.sleep(for: .milliseconds(100))

        #expect(!manager.resultUpdatesEnabled)
        #expect(!manager.hasResultSubscriptions)
        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == [])
        #expect(probe.requests == [
            "PUT /api/push-devices",
            "POST /api/result-subscriptions"
        ])

        probe.releaseSubscriptionRequest()
        await syncTask.value
        await disableTask.value

        #expect(probe.requests == [
            "PUT /api/push-devices",
            "POST /api/result-subscriptions",
            "DELETE /api/push-devices",
            "DELETE /api/result-subscriptions"
        ])
    }

    @Test func disableKeepsLocalStateClearedWhenBackendDeletionFails() async throws {
        let suite = "NotificationManagerTests.failedRemoteDisable"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "notificationResultUpdatesEnabled")
        defaults.set(["20J21A0101"], forKey: "notificationSubscribedRolls")

        let probe = NotificationMutationProbe(responseStatusCode: 503)
        NotificationMutationURLProtocol.probe = probe
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotificationMutationURLProtocol.self]
        let client = APIClient(
            baseURL: URL(string: "https://example.test/api/")!,
            session: URLSession(configuration: configuration),
            apiKey: "test-key"
        )
        let manager = NotificationManager(client: client, defaults: defaults)

        await manager.disableResultUpdates()

        #expect(!manager.resultUpdatesEnabled)
        #expect(!manager.hasResultSubscriptions)
        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == [])
        #expect(manager.lastFailure != nil)
        #expect(probe.requests == [
            "DELETE /api/push-devices",
            "DELETE /api/result-subscriptions"
        ])
    }

    @Test func clearKeepsLocalSubscriptionsEmptyWhenBackendDeletionFails() async throws {
        let suite = "NotificationManagerTests.failedRemoteClear"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defaults.set(true, forKey: "notificationResultUpdatesEnabled")
        defaults.set(["20J21A0101"], forKey: "notificationSubscribedRolls")

        let probe = NotificationMutationProbe(responseStatusCode: 503)
        NotificationMutationURLProtocol.probe = probe
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [NotificationMutationURLProtocol.self]
        let client = APIClient(
            baseURL: URL(string: "https://example.test/api/")!,
            session: URLSession(configuration: configuration),
            apiKey: "test-key"
        )
        let manager = NotificationManager(client: client, defaults: defaults)

        await manager.removeResultSubscriptions()

        #expect(manager.resultUpdatesEnabled)
        #expect(!manager.hasResultSubscriptions)
        #expect(defaults.stringArray(forKey: "notificationSubscribedRolls") == [])
        #expect(manager.lastFailure != nil)
        #expect(probe.requests == ["DELETE /api/result-subscriptions"])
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

private final class NotificationMutationProbe: @unchecked Sendable {
    private let lock = NSLock()
    private let subscriptionRequestGate = DispatchSemaphore(value: 0)
    let responseStatusCode: Int
    private var recordedRequests: [String] = []
    private var isSubscriptionRequestBlocked = false

    init(responseStatusCode: Int = 204) {
        self.responseStatusCode = responseStatusCode
    }

    var requests: [String] {
        lock.withLock { recordedRequests }
    }

    var hasBlockedSubscriptionRequest: Bool {
        lock.withLock { isSubscriptionRequestBlocked }
    }

    func record(_ request: URLRequest) -> Bool {
        lock.withLock {
            recordedRequests.append("\(request.httpMethod ?? "GET") \(request.url?.path ?? "")")
            let shouldBlock = request.httpMethod == "POST"
                && request.url?.path == "/api/result-subscriptions"
            if shouldBlock {
                isSubscriptionRequestBlocked = true
            }
            return shouldBlock
        }
    }

    func waitForSubscriptionRelease() {
        subscriptionRequestGate.wait()
    }

    func releaseSubscriptionRequest() {
        subscriptionRequestGate.signal()
    }
}

private final class NotificationMutationURLProtocol: URLProtocol {
    nonisolated(unsafe) static var probe = NotificationMutationProbe()

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let shouldBlock = Self.probe.record(request)
        if shouldBlock {
            Self.probe.waitForSubscriptionRelease()
        }
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: Self.probe.responseStatusCode,
            httpVersion: nil,
            headerFields: nil
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
