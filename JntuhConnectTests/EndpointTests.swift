import Foundation
import Testing
@testable import JntuhConnect

struct EndpointTests {
    @Test func academicResultBuildsEncodedQueryURL() throws {
        let endpoint = Endpoint.academicResult(rollNumber: "22J21A0501")
        let url = try endpoint.url(relativeTo: URL(string: "https://jntuhresults.dhethi.com/api/")!)
        #expect(url.absoluteString == "https://jntuhresults.dhethi.com/api/getAcademicResult?rollNumber=22J21A0501")
    }

    @Test func notificationsIncludesPaginationAndSupportedCategory() throws {
        let endpoint = Endpoint.notifications(page: 2, category: "results")
        let url = try endpoint.url(relativeTo: URL(string: "https://jntuhresults.dhethi.com/api/")!)
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        #expect(components?.queryItems?.contains(URLQueryItem(name: "page", value: "2")) == true)
        #expect(components?.queryItems?.contains(URLQueryItem(name: "category", value: "results")) == true)
    }

    @Test func notificationsRejectsInvalidPageAndUnsupportedCategory() {
        #expect(throws: APIError.self) {
            try Endpoint.notifications(page: 0, category: "all")
                .url(relativeTo: URL(string: "https://jntuhresults.dhethi.com/api/")!)
        }
        #expect(throws: APIError.self) {
            try Endpoint.notifications(page: 1, category: "exams")
                .url(relativeTo: URL(string: "https://jntuhresults.dhethi.com/api/")!)
        }
    }

    @Test func extendedResultEndpointsUseBackendContractNames() throws {
        let base = URL(string: "https://example.com/api/")!
        let contrast = try Endpoint.resultContrast(first: "18E51A0479", second: "18E51A0478").url(relativeTo: base)
        #expect(contrast.query?.contains("rollNumber1=18E51A0479") == true)
        #expect(contrast.query?.contains("rollNumber2=18E51A0478") == true)
        #expect(try Endpoint.classResults(rollNumber: "18E51A0479", type: "academicresult").url(relativeTo: base).absoluteString.contains("getClassResults"))
    }
}

@MainActor
struct UpdatesStoreTests {
    @Test func loadsSuccessivePagesAndStopsAtTheEmptyPage() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [UpdatesPaginationURLProtocol.self]
        let client = APIClient(
            baseURL: URL(string: "https://example.test/api/")!,
            session: URLSession(configuration: configuration),
            apiKey: "test-key"
        )
        let store = UpdatesStore(client: client)

        await store.load()
        #expect(store.updates.map(\.title) == ["Update 1", "Update 2"])
        #expect(store.canLoadMore)

        await store.loadNextPage()
        #expect(store.updates.map(\.title) == ["Update 1", "Update 2", "Update 3"])
        #expect(store.canLoadMore)

        await store.loadNextPage()
        #expect(store.updates.map(\.title) == ["Update 1", "Update 2", "Update 3"])
        #expect(!store.canLoadMore)
    }
}

private final class UpdatesPaginationURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let components = request.url.flatMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)
        }
        let page = components?.queryItems?.first(where: { $0.name == "page" })?.value
        let json: String

        switch page {
        case "1":
            json = Self.notificationsJSON(ids: [1, 2])
        case "2":
            json = Self.notificationsJSON(ids: [3])
        default:
            json = "[]"
        }

        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func notificationsJSON(ids: [Int]) -> String {
        let notifications = ids.map { id in
            """
            {
              "date": "2026-07-25",
              "link": "https://results.jntuh.ac.in/update/\(id)",
              "releaseDate": "Today",
              "title": "Update \(id)",
              "category": "results"
            }
            """
        }
        return "[\(notifications.joined(separator: ","))]"
    }
}
