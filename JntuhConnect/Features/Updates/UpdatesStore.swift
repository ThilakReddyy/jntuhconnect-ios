import Foundation
import Observation

@MainActor
@Observable
final class UpdatesStore {
    private(set) var updates: [LatestNotification] = []
    private(set) var isLoading = false
    private(set) var errorMessage: String?
    private(set) var paginationErrorMessage: String?
    private(set) var canLoadMore = true
    var category = "all" {
        didSet {
            if category != oldValue {
                requestID = nil
                updates = []
                isLoading = false
                errorMessage = nil
                paginationErrorMessage = nil
                nextPage = 1
                canLoadMore = true
            }
        }
    }
    private let client: APIClient
    private var requestID: UUID?
    private var nextPage = 1

    init(client: APIClient = .live) { self.client = client }

    func load() async {
        nextPage = 1
        canLoadMore = true
        paginationErrorMessage = nil
        await loadPage(1, replacingUpdates: true)
    }

    func loadNextPage() async {
        guard !isLoading, canLoadMore, !updates.isEmpty else { return }
        await loadPage(nextPage, replacingUpdates: false)
    }

    private func loadPage(_ page: Int, replacingUpdates: Bool) async {
        let id = UUID()
        requestID = id
        isLoading = true
        if replacingUpdates {
            errorMessage = nil
        } else {
            paginationErrorMessage = nil
        }

        do {
            let response = try await client.fetch(
                [LatestNotification].self,
                endpoint: .notifications(page: page, category: category)
            )
            guard requestID == id else { return }

            let previousCount = updates.count
            if replacingUpdates {
                updates = response
            } else {
                let existingIDs = Set(updates.map(\.id))
                updates.append(contentsOf: response.filter { !existingIDs.contains($0.id) })
            }

            let addedNewUpdates = replacingUpdates || updates.count > previousCount
            canLoadMore = !response.isEmpty && addedNewUpdates
            nextPage = page + 1
            isLoading = false
        } catch is CancellationError {
            if requestID == id { isLoading = false }
        } catch {
            guard requestID == id else { return }
            let message = (error as? LocalizedError)?.errorDescription ?? "Unable to load updates."
            if replacingUpdates {
                errorMessage = message
            } else {
                paginationErrorMessage = message
            }
            isLoading = false
        }
    }
}
