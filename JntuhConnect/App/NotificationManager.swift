import Foundation
import Observation
import OSLog
import UIKit
import UserNotifications

enum NotificationLog {
    static let logger = Logger(
        subsystem: "com.dhethi.jntuhconnect.ios",
        category: "Notifications"
    )
}

enum NotificationPermissionStatus: String, Sendable {
    case notRequested
    case allowed
    case denied
}

enum NotificationRoute: Hashable, Sendable {
    case updates
    case student(RollNumber)
}

private struct APNSDeviceRegistration: Encodable, Sendable {
    let deviceId: String
    let deviceToken: String
    let environment: String
}

private struct ResultNotificationSubscription: Encodable, Sendable {
    let deviceId: String
    let deviceToken: String
    let rollNumber: String
    let platform = "ios"
    let environment: String
}

/// UserNotifications delivers delegate objects across an Objective-C callback
/// boundary without Sendable annotations. The delegate transfers ownership of
/// this response to the main actor and does not access it afterward.
private struct NotificationResponseTransfer: @unchecked Sendable {
    let response: UNNotificationResponse
    let completionHandler: () -> Void
}

private struct NotificationPresentationTransfer: @unchecked Sendable {
    let completionHandler: (UNNotificationPresentationOptions) -> Void
}

@MainActor
@Observable
final class NotificationManager {
    static let shared = NotificationManager()

    private(set) var permissionStatus: NotificationPermissionStatus = .notRequested
    private(set) var resultUpdatesEnabled: Bool
    private(set) var lastFailure: RequestFailure?
    private(set) var isSyncing = false
    private(set) var pendingRoute: NotificationRoute?
    private(set) var isStartupPromptPresented = false

    private let client: APIClient
    private let defaults: UserDefaults
    private let notificationCenter: UNUserNotificationCenter
    private let deviceID: UUID
    private var deviceToken: String?
    private var subscribedRolls: Set<String>
    private var backendMutationTail: Task<Void, Never>?
    private var backendMutationTailID = 0
    private var pendingBackendMutationCount = 0

    private let deviceIDKey = "notificationDeviceID"
    private let rollsKey = "notificationSubscribedRolls"
    private let remoteRegistrationKey = "notificationRemoteRegistrationStored"
    private let resultUpdatesEnabledKey = "notificationResultUpdatesEnabled"
    private let startupPromptShownKey = "notificationStartupPromptShown"

    var hasResultSubscriptions: Bool { !subscribedRolls.isEmpty }

    var resultUpdatesStatusTitle: String {
        guard resultUpdatesEnabled else { return "Off" }
        return switch permissionStatus {
        case .allowed: "On"
        case .denied: "Off in System Settings"
        case .notRequested: "Needs Permission"
        }
    }

    init(
        client: APIClient = .live,
        defaults: UserDefaults = .standard,
        notificationCenter: UNUserNotificationCenter = .current(),
        initialPermissionStatus: NotificationPermissionStatus = .notRequested
    ) {
        self.client = client
        self.defaults = defaults
        self.notificationCenter = notificationCenter
        permissionStatus = initialPermissionStatus
        resultUpdatesEnabled = defaults.bool(forKey: resultUpdatesEnabledKey)

        if let stored = defaults.string(forKey: deviceIDKey), let id = UUID(uuidString: stored) {
            deviceID = id
        } else {
            let id = UUID()
            deviceID = id
            defaults.set(id.uuidString.lowercased(), forKey: deviceIDKey)
        }
        subscribedRolls = Set(defaults.stringArray(forKey: rollsKey) ?? [])
        if !resultUpdatesEnabled, !subscribedRolls.isEmpty {
            subscribedRolls.removeAll()
            defaults.removeObject(forKey: rollsKey)
        }
    }

    func start() async {
        await refreshAuthorizationStatus()
        NotificationLog.logger.info("Notification startup status: \(self.permissionStatus.rawValue, privacy: .public)")
        if resultUpdatesEnabled, permissionStatus == .allowed {
            UIApplication.shared.registerForRemoteNotifications()
        } else if !resultUpdatesEnabled {
            await unregisterRemoteDeviceIfNeeded()
        }
    }

    func scheduleStartupPrompt() async {
        #if DEBUG
        let forcePrompt = ProcessInfo.processInfo.arguments.contains("-ui-test-startup-notification-prompt")
        let isRunningUITests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
            || ProcessInfo.processInfo.environment["XCTestBundlePath"] != nil
        if isRunningUITests, !forcePrompt { return }
        #else
        let forcePrompt = false
        #endif

        if !forcePrompt {
            await refreshAuthorizationStatus()
            guard permissionStatus == .notRequested,
                  !resultUpdatesEnabled,
                  !defaults.bool(forKey: startupPromptShownKey) else { return }
        }

        #if DEBUG
        let promptDelay: Duration = forcePrompt ? .milliseconds(250) : .seconds(7)
        #else
        let promptDelay: Duration = .seconds(7)
        #endif

        do {
            try await Task.sleep(for: promptDelay)
        } catch {
            return
        }

        guard UIApplication.shared.applicationState == .active,
              !isPresentingAnotherModal else { return }
        if !forcePrompt {
            await refreshAuthorizationStatus()
            guard permissionStatus == .notRequested,
                  !resultUpdatesEnabled,
                  !defaults.bool(forKey: startupPromptShownKey) else { return }
        }

        defaults.set(true, forKey: startupPromptShownKey)
        isStartupPromptPresented = true
    }

    func dismissStartupPrompt() {
        isStartupPromptPresented = false
    }

    private var isPresentingAnotherModal: Bool {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .rootViewController?
            .presentedViewController != nil
    }

    /// Records a valid searched roll only after the user has explicitly opted
    /// in to result updates. If APNs registration has already completed, the
    /// backend subscription is sent in the same flow; otherwise the token
    /// callback syncs it as soon as it arrives.
    func subscribeToResultNotifications(rollNumber: RollNumber) async {
        guard resultUpdatesEnabled, rollNumber.isValid else { return }
        let inserted = subscribedRolls.insert(rollNumber.rawValue).inserted
        persistRolls()
        NotificationLog.logger.debug("Result subscription saved locally; new=\(inserted), total=\(self.subscribedRolls.count)")

        if permissionStatus == .allowed {
            if deviceToken == nil {
                UIApplication.shared.registerForRemoteNotifications()
            }
            if inserted || lastFailure != nil {
                await syncIfPossible()
            }
        }
    }

    func enableResultUpdates() async {
        dismissStartupPrompt()
        do {
            let granted: Bool
            if permissionStatus == .notRequested {
                granted = try await notificationCenter.requestAuthorization(
                    options: [.alert, .badge, .sound]
                )
            } else {
                granted = permissionStatus == .allowed
            }
            permissionStatus = granted ? .allowed : .denied
            NotificationLog.logger.info("Notification permission response: granted=\(granted)")
            lastFailure = nil
            if granted {
                resultUpdatesEnabled = true
                defaults.set(true, forKey: resultUpdatesEnabledKey)
                UIApplication.shared.registerForRemoteNotifications()
            }
        } catch {
            lastFailure = .message("Notifications couldn’t be enabled. Please try again.")
            await refreshAuthorizationStatus()
        }
    }

    func disableResultUpdates() async {
        lastFailure = nil
        resultUpdatesEnabled = false
        defaults.set(false, forKey: resultUpdatesEnabledKey)
        subscribedRolls.removeAll()
        persistRolls()
        await removeRemoteRegistration()
    }

    func receivedDeviceToken(_ data: Data) async {
        let token = data.map { String(format: "%02x", $0) }.joined()
        let isDuplicate = token == deviceToken
        deviceToken = token
        NotificationLog.logger.info("Received APNs device token; duplicate=\(isDuplicate)")
        await syncIfPossible()
    }

    func failedToRegister(error: Error) {
        lastFailure = .message("This device couldn’t register for notifications.")
    }

    func refreshAuthorizationStatus() async {
        let settings = await notificationCenter.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            permissionStatus = .allowed
        case .denied:
            permissionStatus = .denied
            await unregisterRemoteDeviceIfNeeded()
        case .notDetermined:
            permissionStatus = .notRequested
        @unknown default:
            permissionStatus = .notRequested
        }
    }

    func removeResultSubscriptions() async {
        lastFailure = nil
        subscribedRolls.removeAll()
        persistRolls()
        await enqueueBackendMutation {
            await self.performResultSubscriptionRemoval()
        }
    }

    func handleNotification(userInfo: [AnyHashable: Any]) {
        handleNotification(
            destination: userInfo["destination"] as? String,
            rollNumber: userInfo["rollNumber"] as? String
        )
    }

    func handleNotification(destination: String?, rollNumber rawRoll: String?) {
        if destination == "student-result",
           let rawRoll {
            let roll = RollNumber(rawRoll)
            if roll.isValid {
                pendingRoute = .student(roll)
                NotificationLog.logger.info("Queued student-result notification route")
                return
            }
        }
        pendingRoute = .updates
        NotificationLog.logger.info("Queued updates notification route")
    }

    func consumePendingRoute() -> NotificationRoute? {
        defer { pendingRoute = nil }
        return pendingRoute
    }

    func restorePendingRoute(_ route: NotificationRoute) {
        pendingRoute = route
    }

    func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func syncIfPossible() async {
        guard resultUpdatesEnabled,
              permissionStatus == .allowed,
              deviceToken != nil else { return }
        await enqueueBackendMutation {
            guard self.resultUpdatesEnabled,
                  self.permissionStatus == .allowed,
                  let deviceToken = self.deviceToken else { return }
            await self.performSync(deviceToken: deviceToken)
        }
    }

    private func performSync(deviceToken: String) async {
        let registration = APNSDeviceRegistration(
            deviceId: deviceID.uuidString.lowercased(),
            deviceToken: deviceToken,
            environment: Self.apnsEnvironment
        )
        do {
            NotificationLog.logger.debug("Starting APNs registration sync for \(self.subscribedRolls.count) saved result subscriptions")
            try await client.send(registration, endpoint: .pushDevice(), method: .put)
            defaults.set(true, forKey: remoteRegistrationKey)
            for rollNumber in subscribedRolls.sorted() {
                let subscription = ResultNotificationSubscription(
                    deviceId: registration.deviceId,
                    deviceToken: deviceToken,
                    rollNumber: rollNumber,
                    environment: registration.environment
                )
                try await client.send(
                    subscription,
                    endpoint: .resultSubscriptions(),
                    method: .post
                )
            }
            lastFailure = nil
            NotificationLog.logger.info("APNs registration sync completed")
        } catch {
            lastFailure = .from(error, fallback: "Notification registration couldn’t be completed. Please try again.")
            NotificationLog.logger.error("APNs registration sync failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func persistRolls() {
        defaults.set(subscribedRolls.sorted(), forKey: rollsKey)
    }

    private func unregisterRemoteDeviceIfNeeded() async {
        await enqueueBackendMutation {
            guard self.defaults.bool(forKey: self.remoteRegistrationKey) else { return }
            await self.performRemoteRegistrationRemoval()
        }
    }

    private func removeRemoteRegistration() async {
        await enqueueBackendMutation {
            await self.performRemoteRegistrationRemoval()
        }
    }

    private func performResultSubscriptionRemoval() async {
        do {
            try await client.send(
                endpoint: .resultSubscriptions(deviceID: deviceID),
                method: .delete
            )
        } catch {
            lastFailure = .from(error, fallback: "Saved notification subscriptions couldn’t be removed. Please try again.")
        }
    }

    private func performRemoteRegistrationRemoval() async {
        var removalError: Error?
        do {
            try await client.send(
                endpoint: .pushDevice(deviceID: deviceID),
                method: .delete
            )
        } catch {
            removalError = error
        }
        do {
            try await client.send(
                endpoint: .resultSubscriptions(deviceID: deviceID),
                method: .delete
            )
        } catch {
            removalError = removalError ?? error
        }
        if let removalError {
            lastFailure = .from(removalError, fallback: "Notification registration couldn’t be removed. Please try again.")
        } else {
            defaults.set(false, forKey: remoteRegistrationKey)
            lastFailure = nil
        }
    }

    private func enqueueBackendMutation(
        _ operation: @escaping @MainActor @Sendable () async -> Void
    ) async {
        let previous = backendMutationTail
        backendMutationTailID += 1
        let operationID = backendMutationTailID
        pendingBackendMutationCount += 1
        isSyncing = true

        let task = Task { @MainActor in
            if let previous {
                await previous.value
            }
            await operation()
        }
        backendMutationTail = task
        await task.value

        pendingBackendMutationCount -= 1
        isSyncing = pendingBackendMutationCount > 0
        if backendMutationTailID == operationID {
            backendMutationTail = nil
        }
    }

    private static var apnsEnvironment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }
}

final class NotificationAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationLog.logger.info("Installed notification center delegate")
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ui-test-notification-updates") {
            NotificationManager.shared.handleNotification(
                destination: "updates",
                rollNumber: nil
            )
        }
        if ProcessInfo.processInfo.arguments.contains("-ui-test-notification-student") {
            NotificationManager.shared.handleNotification(
                destination: "student-result",
                rollNumber: "18E51A0479"
            )
        }
        if ProcessInfo.processInfo.arguments.contains("-ui-test-notification-active") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                NotificationManager.shared.handleNotification(
                    destination: "updates",
                    rollNumber: nil
                )
            }
        }
        #endif
        Task { @MainActor in
            await NotificationManager.shared.start()
        }
        return true
    }

    func application(
        _ application: UIApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        Task { @MainActor in
            await NotificationManager.shared.receivedDeviceToken(deviceToken)
        }
    }

    func application(
        _ application: UIApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        Task { @MainActor in
            NotificationManager.shared.failedToRegister(error: error)
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        let transfer = NotificationPresentationTransfer(
            completionHandler: completionHandler
        )
        DispatchQueue.main.async {
            NotificationLog.logger.info("Presenting notification while app is foregrounded")
            transfer.completionHandler([.banner, .list, .sound])
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let transfer = NotificationResponseTransfer(
            response: response,
            completionHandler: completionHandler
        )
        DispatchQueue.main.async {
            // UNUserNotificationCenter may invoke this delegate on a background
            // thread. UIKit also performs state restoration immediately after
            // this completion returns, so both response handling and completion
            // must occur on the main queue.
            let userInfo = transfer.response.notification.request.content.userInfo
            NotificationLog.logger.info("Handling notification response on main thread")
            NotificationManager.shared.handleNotification(
                destination: userInfo["destination"] as? String,
                rollNumber: userInfo["rollNumber"] as? String
            )
            transfer.completionHandler()
        }
    }
}
