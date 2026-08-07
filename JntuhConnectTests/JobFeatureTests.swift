import Foundation
import Testing
@testable import JntuhConnect

struct JobFeatureTests {
    @Test func jobsEndpointUsesBackendQueryContract() throws {
        let endpoint = Endpoint.jobs(
            page: 2,
            pageSize: 20,
            keyword: "Swift iOS",
            type: .fullTime,
            companyType: .product,
            remote: true
        )
        let url = try endpoint.url(relativeTo: URL(string: "https://example.test/api/")!)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []

        #expect(url.path == "/api/jobs")
        #expect(items.contains(URLQueryItem(name: "page", value: "2")))
        #expect(items.contains(URLQueryItem(name: "pageSize", value: "20")))
        #expect(items.contains(URLQueryItem(name: "keyword", value: "Swift iOS")))
        #expect(items.contains(URLQueryItem(name: "type", value: "FULL_TIME")))
        #expect(items.contains(URLQueryItem(name: "companyType", value: "PRODUCT")))
        #expect(items.contains(URLQueryItem(name: "remote", value: "true")))
    }

    @Test func jobsEndpointOmitsEmptyOptionalFilters() throws {
        let url = try Endpoint.jobs(
            page: 1,
            pageSize: 20,
            keyword: "",
            type: nil,
            companyType: nil,
            remote: nil
        ).url(relativeTo: URL(string: "https://example.test/api/")!)

        let names = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map(\.name)
        #expect(names == ["page", "pageSize"])
    }

    @Test func decodesJobsResponseAndBuildsDisplayValues() throws {
        let data = Data(#"""
        {
          "page": 1, "pageSize": 20, "count": 1, "hasMore": false,
          "jobs": [{
            "id": "job-1", "title": "iOS Engineer", "description": "Build native apps",
            "company": "Example Pvt Ltd", "companyCanonical": "Example",
            "companyType": "PRODUCT", "isProductBased": true, "isFresher": true,
            "companyLogo": null, "type": "FULL_TIME", "experience": "0-2 years",
            "experienceMin": 0, "experienceMax": 2, "salary": null,
            "tags": ["Swift", "iOS"], "applicationUrl": "https://careers.example.com/job-1",
            "isRemote": true, "eligibilityScope": "INDIA_REMOTE",
            "postedAt": "2026-08-07T04:30:00Z", "source": "example",
            "locations": ["Hyderabad", "Remote"]
          }]
        }
        """#.utf8)

        let response = try JSONDecoder().decode(JobsResponse.self, from: data)
        let job = try #require(response.jobs.first)

        #expect(job.displayCompany == "Example")
        #expect(job.displayLocation == "Hyderabad, Remote")
        #expect(job.experienceLabel == "0–2 years")
        #expect(job.applicationURL?.host == "careers.example.com")
    }

    @Test func rejectsNonWebApplicationLinks() throws {
        let data = Data(#"""
        {
          "id":"1","title":"Role","description":"","company":"Company",
          "companyCanonical":null,"companyType":"OTHER","isProductBased":false,
          "isFresher":true,"companyLogo":null,"type":"INTERN","experience":null,
          "experienceMin":null,"experienceMax":null,"salary":null,"tags":[],
          "applicationUrl":"javascript:alert(1)","isRemote":false,
          "eligibilityScope":null,"postedAt":null,"source":"company","locations":[]
        }
        """#.utf8)

        let job = try JSONDecoder().decode(Job.self, from: data)
        #expect(job.applicationURL == nil)
        #expect(job.displayLocation == "India")
        #expect(job.experienceLabel == "Students & graduates")
    }
}

@MainActor
struct CareersPaginationTests {
    @Test func prefetchesEveryPageUntilBackendReportsTheEnd() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [JobsPaginationURLProtocol.self]
        let client = APIClient(
            baseURL: URL(string: "https://example.test/api/")!,
            session: URLSession(configuration: configuration),
            apiKey: "test-key"
        )
        let store = CareersStore(client: client)

        await store.load()
        #expect(store.jobs.count == 20)
        #expect(store.hasMore)

        await store.loadNextPageIfNeeded(currentJob: store.jobs[12])
        #expect(store.jobs.count == 40)
        #expect(store.hasMore)

        await store.loadNextPageIfNeeded(currentJob: store.jobs[32])
        #expect(store.jobs.count == 43)
        #expect(!store.hasMore)
    }
}

private final class JobsPaginationURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let components = request.url.flatMap {
            URLComponents(url: $0, resolvingAgainstBaseURL: false)
        }
        let page = components?.queryItems?.first(where: { $0.name == "page" })?.value
        let range: ClosedRange<Int>
        let hasMore: Bool

        switch page {
        case "1":
            range = 1...20
            hasMore = true
        case "2":
            range = 21...40
            hasMore = true
        default:
            range = 41...43
            hasMore = false
        }

        let jobs = range.map(Self.jobJSON).joined(separator: ",")
        let body = #"{"page":\#(page ?? "1"),"pageSize":20,"count":\#(range.count),"hasMore":\#(hasMore),"jobs":[\#(jobs)]}"#
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private static func jobJSON(_ id: Int) -> String {
        #"{"id":"job-\#(id)","title":"Role \#(id)","description":"","company":"Company","companyCanonical":null,"companyType":"OTHER","isProductBased":false,"isFresher":true,"companyLogo":null,"type":"FULL_TIME","experience":null,"experienceMin":0,"experienceMax":2,"salary":null,"tags":[],"applicationUrl":"https://example.test/jobs/\#(id)","isRemote":false,"eligibilityScope":"INDIA_ONSITE","postedAt":null,"source":"company","locations":["India"]}"#
    }
}
