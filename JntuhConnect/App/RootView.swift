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
    @Environment(\.scenePhase) private var scenePhase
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
        .sheet(isPresented: startupNotificationPromptBinding) {
            NotificationStartupPromptView(
                enable: {
                    Task { await notificationManager.enableResultUpdates() }
                },
                notNow: {
                    notificationManager.dismissStartupPrompt()
                }
            )
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await notificationManager.scheduleStartupPrompt()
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

    private var startupNotificationPromptBinding: Binding<Bool> {
        Binding(
            get: { notificationManager.isStartupPromptPresented },
            set: { isPresented in
                if !isPresented { notificationManager.dismissStartupPrompt() }
            }
        )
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

private struct NotificationStartupPromptView: View {
    let enable: () -> Void
    let notNow: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Image(systemName: "bell.badge.fill")
                        .font(.system(size: 32, weight: .semibold))
                        .foregroundStyle(Color.appGold)
                        .frame(width: 72, height: 72)
                        .background(Color.appSurface, in: Circle())
                        .overlay {
                            Circle().stroke(Color.appOutline.opacity(0.45), lineWidth: 0.5)
                        }
                        .accessibilityHidden(true)

                    VStack(spacing: 8) {
                        Text("Stay updated")
                            .font(.title2.bold())
                        Text("Get notified about important JNTUH updates and results for hall ticket numbers you search.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Label("Notifications are optional", systemImage: "hand.raised")
                            .font(.subheadline.weight(.semibold))
                        Text("If you enable them, a random installation identifier, your Apple push token, and hall ticket numbers you search afterward are sent securely to JNTUH Connect. They are used only to deliver relevant notifications—never for advertising or tracking.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(spacing: 10) {
                        Button("Enable notifications", systemImage: "bell.badge", action: enable)
                            .buttonStyle(.borderedProminent)
                            .tint(.primary)
                            .foregroundStyle(Color.appBackground)
                            .controlSize(.large)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("notifications.startup.enable")

                        Button("Not now", action: notNow)
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .accessibilityIdentifier("notifications.startup.notNow")

                        Link("Read the privacy policy", destination: AppInformation.privacyPolicyURL)
                            .font(.footnote.weight(.medium))
                            .accessibilityIdentifier("notifications.startup.privacy")
                    }
                }
                .padding(24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Color.appBackground)
            .navigationTitle("Notifications")
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("notifications.startup.prompt")
    }
}
