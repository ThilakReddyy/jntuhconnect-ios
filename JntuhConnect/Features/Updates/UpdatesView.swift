import SwiftUI

struct UpdatesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var store = UpdatesStore()
    @State private var presentedURL: URL?
    private let categories = ["all", "results"]

    var body: some View {
        List {
            Picker("Category", selection: $store.category) {
                ForEach(categories, id: \.self) { Text($0.capitalized).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)

            if store.isLoading && store.updates.isEmpty {
                AppLoadingView(
                    "Loading updates",
                    message: "Checking the latest JNTUH notifications.",
                    compact: true
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } else if let failure = store.failure, store.updates.isEmpty {
                AppRequestErrorView(failure, compact: true) { Task { await store.load() } }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } else if store.updates.isEmpty {
                ContentUnavailableView(
                    "No updates yet",
                    systemImage: "bell",
                    description: Text("New JNTUH notices will appear here when they are published.")
                )
                .listRowBackground(Color.clear)
            } else {
                if let failure = store.failure {
                    AppRequestErrorView(failure, actionTitle: "Refresh again", compact: true) {
                        Task { await store.load() }
                    }
                    .listRowBackground(Color.clear)
                }

                ForEach(store.updates) { update in
                    Button { presentedURL = update.link } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(update.title).font(.headline).foregroundStyle(.primary)
                            HStack {
                                Label(update.category, systemImage: "tag")
                                Spacer(); Text(update.releaseDate)
                            }.font(.caption).foregroundStyle(.secondary)
                        }.padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the update on the JNTUH website")
                    .onAppear {
                        guard update.id == store.updates.last?.id else { return }
                        Task { await store.loadNextPage() }
                    }
                }

                if store.isLoading && !store.updates.isEmpty {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                } else if let failure = store.paginationFailure {
                    AppRequestErrorView(failure, compact: true) {
                        Task { await store.loadNextPage() }
                    }
                    .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Updates")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    dismiss()
                } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .accessibilityIdentifier("updates.back")
            }
        }
        .refreshable { await store.load() }
        .task(id: store.category) { await store.load() }
        .sheet(item: $presentedURL) { InAppBrowser(url: $0).ignoresSafeArea() }
    }
}
