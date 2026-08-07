import SwiftUI

enum AppTab: String, Hashable { case home, explore, profile }

enum AppRoute: Hashable {
    case student(RollNumber, StudentResultSection)
    case extended(ResultRequest)
    case resource(ResourceKind)
    case channels
    case helpCenter
    case privacy
    case updates
}

struct RootView: View {
    @SceneStorage("selectedAppTab") private var selectedTab: AppTab = .home
    @State private var recentStore = RecentSearchStore()
    @State private var path: [AppRoute] = []
    @State private var notificationManager = NotificationManager.shared
    @State private var isRoutingNotification = false
    @State private var isRootReady = false

    var body: some View {
        NavigationStack(path: $path) {
            TabView(selection: $selectedTab) {
                Tab("Home", systemImage: "house", value: .home) {
                    HomeView(recentStore: recentStore, onNavigate: navigate)
                }
                Tab("Explore", systemImage: "safari", value: .explore) {
                    ExploreView(recentStore: recentStore, onNavigate: navigate)
                }
                Tab("Settings", systemImage: "gearshape", value: .profile) {
                    ProfileView(recentStore: recentStore, onNavigate: navigate)
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .tint(.primary)
            .navigationDestination(for: AppRoute.self) { route in
                switch route {
                case .student(let roll, let section):
                    StudentResultView(rollNumber: roll, recentStore: recentStore, initialSection: section)
                case .extended(let request):
                    ExtendedResultView(request: request)
                case .resource(let kind):
                    ContentTreeView(kind: kind, recentStore: recentStore)
                case .channels:
                    ChannelsView()
                case .helpCenter:
                    HelpCenterView()
                case .privacy:
                    PrivacyPolicyView()
                case .updates:
                    UpdatesView()
                }
            }
        }
        .onChange(of: notificationManager.pendingRoute) { _, _ in
            routePendingNotificationIfPossible()
        }
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.didBecomeActiveNotification
        )) { _ in
            routePendingNotificationIfPossible()
        }
        .task {
            // A notification may launch the process before NavigationStack has
            // mounted. Give the root hierarchy one short mount window before
            // handling a retained cold-launch route.
            try? await Task.sleep(for: .milliseconds(100))
            isRootReady = true
            NotificationLog.logger.debug("Root navigation is ready for notification routes")
            routePendingNotificationIfPossible()
        }
    }

    private func navigate(_ route: AppRoute) {
        if case .student(let rollNumber, _) = route {
            Task {
                await notificationManager.subscribeToResultNotifications(
                    rollNumber: rollNumber
                )
            }
        }
        path.append(route)
    }

    private func routePendingNotificationIfPossible() {
        // Read UIKit's live state instead of a scenePhase value captured by a
        // pre-mount SwiftUI task. The captured value can remain `.inactive`
        // after a notification cold-launch has already become active.
        guard UIApplication.shared.applicationState == .active,
              isRootReady,
              notificationManager.pendingRoute != nil,
              !isRoutingNotification else { return }

        isRoutingNotification = true
        NotificationLog.logger.info("Beginning notification navigation")
        Task { @MainActor in
            guard UIApplication.shared.applicationState == .active,
                  let route = notificationManager.consumePendingRoute() else {
                finishNotificationRouting()
                return
            }

            // Reset any route belonging to the previously selected tab first.
            // Switching tabs and pushing in the same render pass can leave a
            // NavigationStack with a blank destination during foregrounding.
            path.removeAll()
            selectedTab = .home
            try? await Task.sleep(for: .milliseconds(100))
            guard UIApplication.shared.applicationState == .active else {
                notificationManager.restorePendingRoute(route)
                NotificationLog.logger.info("Deferred notification navigation because app became inactive")
                finishNotificationRouting()
                return
            }
            switch route {
            case .updates:
                path.append(.updates)
            case .student(let rollNumber):
                path.append(.student(rollNumber, .academic))
            }
            NotificationLog.logger.info("Notification navigation completed")
            finishNotificationRouting()
        }
    }

    private func finishNotificationRouting() {
        isRoutingNotification = false
        if notificationManager.pendingRoute != nil {
            routePendingNotificationIfPossible()
        }
    }
}
