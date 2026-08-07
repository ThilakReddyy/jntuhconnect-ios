import Foundation
import Observation

@MainActor
@Observable
final class CareersStore {
    private(set) var jobs: [Job] = []
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var failure: RequestFailure?
    private(set) var paginationFailure: RequestFailure?
    private(set) var hasMore = false

    var keyword = ""
    private(set) var selectedType: JobType?
    private(set) var selectedCompanyType: CompanyType?
    private(set) var remote: Bool?

    private let client: APIClient
    private var requestID: UUID?
    private var currentPage = 1
    private var loadedQueryIdentity: String?

    init(client: APIClient = .live) {
        self.client = client
    }

    var activeFilterCount: Int {
        [selectedType != nil, selectedCompanyType != nil, remote != nil].filter { $0 }.count
    }

    var queryIdentity: String {
        [keyword.trimmingCharacters(in: .whitespacesAndNewlines), selectedType?.rawValue ?? "", selectedCompanyType?.rawValue ?? "", remote.map(String.init) ?? ""]
            .joined(separator: "|")
    }

    func applyFilters(type: JobType?, companyType: CompanyType?, remote: Bool?) {
        selectedType = type
        selectedCompanyType = companyType
        self.remote = remote
    }

    func clearFilters() {
        applyFilters(type: nil, companyType: nil, remote: nil)
    }

    func load() async {
        currentPage = 1
        hasMore = false
        paginationFailure = nil
        if loadedQueryIdentity != nil, loadedQueryIdentity != queryIdentity {
            jobs = []
        }
        await loadPage(1, replacingJobs: true)
    }

    func loadNextPage() async {
        guard !isLoading, !isLoadingMore, hasMore, !jobs.isEmpty else { return }
        await loadPage(currentPage + 1, replacingJobs: false)
    }

    func loadNextPageIfNeeded(currentJob: Job) async {
        guard hasMore,
              let index = jobs.firstIndex(where: { $0.id == currentJob.id }) else { return }

        // List creates rows lazily. Prefetch before the exact final row so pagination
        // is not dependent on SwiftUI instantiating that row first.
        let prefetchIndex = max(jobs.count - 8, 0)
        guard index >= prefetchIndex else { return }
        await loadNextPage()
    }

    private func loadPage(_ page: Int, replacingJobs: Bool) async {
        let id = UUID()
        requestID = id
        if replacingJobs {
            isLoading = true
            failure = nil
        } else {
            isLoadingMore = true
            paginationFailure = nil
        }

        do {
            let response = try await client.fetch(
                JobsResponse.self,
                endpoint: .jobs(
                    page: page,
                    pageSize: 20,
                    keyword: keyword.trimmingCharacters(in: .whitespacesAndNewlines),
                    type: selectedType,
                    companyType: selectedCompanyType,
                    remote: remote
                )
            )
            guard requestID == id else { return }

            if replacingJobs {
                jobs = response.jobs
                loadedQueryIdentity = queryIdentity
            } else {
                let knownIDs = Set(jobs.map(\.id))
                jobs.append(contentsOf: response.jobs.filter { !knownIDs.contains($0.id) })
            }
            currentPage = response.page
            hasMore = response.hasMore
            isLoading = false
            isLoadingMore = false
        } catch is CancellationError {
            if requestID == id {
                isLoading = false
                isLoadingMore = false
            }
        } catch {
            guard requestID == id else { return }
            let requestFailure = RequestFailure.from(error, fallback: "We couldn’t load opportunities. Please try again.")
            if replacingJobs {
                failure = requestFailure
            } else {
                paginationFailure = requestFailure
            }
            isLoading = false
            isLoadingMore = false
        }
    }
}
