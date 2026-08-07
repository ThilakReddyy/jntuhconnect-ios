import Foundation

enum Endpoint: Sendable {
    case academicResult(rollNumber: String)
    case allResults(rollNumber: String)
    case backlogs(rollNumber: String)
    case credits(rollNumber: String)
    case resultContrast(first: String, second: String)
    case classResults(rollNumber: String, type: String)
    case notifications(page: Int, category: String)
    case jobs(page: Int, pageSize: Int, keyword: String, type: JobType?, companyType: CompanyType?, remote: Bool?)
    case pushDevice(deviceID: UUID? = nil)
    case resultSubscriptions(deviceID: UUID? = nil)
    case calendars
    case syllabus

    private var path: String {
        switch self {
        case .academicResult: "getAcademicResult"
        case .allResults: "getAllResult"
        case .backlogs: "getBacklogs"
        case .credits: "getCreditsChecker"
        case .resultContrast: "getResultContrast"
        case .classResults: "getClassResults"
        case .notifications: "notifications"
        case .jobs: "jobs"
        case .pushDevice: "push-devices"
        case .resultSubscriptions: "result-subscriptions"
        case .calendars: "calendars"
        case .syllabus: "syllabus"
        }
    }

    private var queryItems: [URLQueryItem] {
        switch self {
        case .academicResult(let rollNumber), .allResults(let rollNumber),
             .backlogs(let rollNumber), .credits(let rollNumber):
            [URLQueryItem(name: "rollNumber", value: rollNumber)]
        case .resultContrast(let first, let second):
            [
                URLQueryItem(name: "rollNumber1", value: first),
                URLQueryItem(name: "rollNumber2", value: second)
            ]
        case .classResults(let rollNumber, let type):
            [URLQueryItem(name: "rollNumber", value: rollNumber), URLQueryItem(name: "type", value: type)]
        case .notifications(let page, let category):
            [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "category", value: category)]
        case .jobs(let page, let pageSize, let keyword, let type, let companyType, let remote):
            [
                URLQueryItem(name: "page", value: String(page)),
                URLQueryItem(name: "pageSize", value: String(pageSize)),
                URLQueryItem(name: "keyword", value: keyword.isEmpty ? nil : keyword),
                URLQueryItem(name: "type", value: type?.rawValue),
                URLQueryItem(name: "companyType", value: companyType?.rawValue),
                URLQueryItem(name: "remote", value: remote.map(String.init))
            ].filter { $0.value != nil }
        case .pushDevice(let deviceID), .resultSubscriptions(let deviceID):
            deviceID.map { [URLQueryItem(name: "deviceId", value: $0.uuidString.lowercased())] } ?? []
        case .calendars, .syllabus:
            []
        }
    }

    func url(relativeTo baseURL: URL) throws -> URL {
        if case .notifications(let page, let category) = self {
            guard page >= 1, ["all", "results"].contains(category) else {
                throw APIError.invalidRequest
            }
        }
        if case .jobs(let page, let pageSize, let keyword, _, _, _) = self,
           page < 1 || !(1...100).contains(pageSize) || keyword.count > 100 {
            throw APIError.invalidRequest
        }
        guard var components = URLComponents(
            url: baseURL.appending(path: path, directoryHint: .notDirectory),
            resolvingAgainstBaseURL: false
        ) else { throw APIError.invalidURL }
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else { throw APIError.invalidURL }
        return url
    }
}

enum APIError: LocalizedError, Sendable {
    case invalidURL
    case invalidRequest
    case missingAPIConfiguration
    case invalidResponse
    case httpStatus(Int, String?)
    case decoding
    case pending(String)
    case rateLimited(retryAfter: TimeInterval?)
    case offline
    case timedOut

    var errorDescription: String? {
        switch self {
        case .invalidURL: "The request URL is invalid."
        case .invalidRequest: "The request contains unsupported values."
        case .missingAPIConfiguration: "This build is missing its public API access configuration."
        case .invalidResponse: "The server returned an invalid response."
        case .httpStatus(_, let message): message ?? "JNTUH Results is unavailable right now."
        case .decoding: "The result format has changed. Please update the app."
        case .pending(let message): message
        case .rateLimited(let retryAfter):
            if let retryAfter { "Too many requests. Try again in \(Int(retryAfter)) seconds." }
            else { "Too many requests. Please wait and try again." }
        case .offline: "You appear to be offline."
        case .timedOut: "The request took too long. Please try again."
        }
    }
}

enum RequestFailureKind: Sendable, Equatable {
    case offline
    case timedOut
    case server
    case rateLimited
    case updateRequired
    case request
}

struct RequestFailure: Sendable, Equatable {
    let kind: RequestFailureKind
    let title: String
    let message: String
    let symbol: String
    let suggestions: [String]

    init(
        kind: RequestFailureKind,
        title: String,
        message: String,
        symbol: String,
        suggestions: [String] = []
    ) {
        self.kind = kind
        self.title = title
        self.message = message
        self.symbol = symbol
        self.suggestions = suggestions
    }

    static func from(_ error: Error, fallback: String = "We couldn’t complete the request. Please try again.") -> RequestFailure {
        guard let apiError = error as? APIError else {
            return RequestFailure(
                kind: .request,
                title: "Something went wrong",
                message: fallback,
                symbol: "exclamationmark.triangle"
            )
        }

        switch apiError {
        case .offline:
            return RequestFailure(
                kind: .offline,
                title: "You’re offline",
                message: "Turn on Wi-Fi or mobile data, then try again.",
                symbol: "wifi.slash",
                suggestions: [
                    "Make sure Wi-Fi or mobile data is turned on.",
                    "Turn Airplane Mode on and off if the connection is stuck.",
                    "Move to an area with a stronger signal."
                ]
            )
        case .timedOut:
            return RequestFailure(
                kind: .timedOut,
                title: "Taking longer than expected",
                message: "Check your connection and try again. The server may also be responding slowly.",
                symbol: "clock.badge.exclamationmark",
                suggestions: [
                    "Check that your connection is stable.",
                    "Wait a moment, then try the request again."
                ]
            )
        case .invalidResponse:
            return serverFailure
        case .httpStatus(let status, let serverMessage):
            if (500...599).contains(status) { return serverFailure }
            return RequestFailure(
                kind: .request,
                title: "Request couldn’t be completed",
                message: serverMessage ?? fallback,
                symbol: "exclamationmark.triangle"
            )
        case .rateLimited(let retryAfter):
            let message = retryAfter.map { "Please wait \(Int($0)) seconds, then try again." }
                ?? "Please wait a moment, then try again."
            return RequestFailure(
                kind: .rateLimited,
                title: "Too many requests",
                message: message,
                symbol: "hourglass"
            )
        case .decoding:
            return RequestFailure(
                kind: .updateRequired,
                title: "App update may be required",
                message: "The server returned a newer format. Check the App Store for an update, then try again.",
                symbol: "arrow.down.app"
            )
        case .missingAPIConfiguration:
            return RequestFailure(
                kind: .request,
                title: "Service setup issue",
                message: "This version can’t connect to the service. Please update the app or contact support.",
                symbol: "wrench.and.screwdriver"
            )
        case .invalidURL, .invalidRequest:
            return RequestFailure(
                kind: .request,
                title: "Request couldn’t be completed",
                message: fallback,
                symbol: "exclamationmark.triangle"
            )
        case .pending(let message):
            return RequestFailure(
                kind: .request,
                title: "Still processing",
                message: message,
                symbol: "clock.arrow.circlepath"
            )
        }
    }

    static func message(_ message: String, title: String = "Something went wrong") -> RequestFailure {
        RequestFailure(kind: .request, title: title, message: message, symbol: "exclamationmark.triangle")
    }

    private static var serverFailure: RequestFailure {
        RequestFailure(
            kind: .server,
            title: "Server unavailable",
            message: "JNTUH Connect can’t reach the server right now. Please try again in a little while.",
            symbol: "server.rack",
            suggestions: [
                "Wait a few minutes, then try again.",
                "If it continues, use Report a Problem from Settings."
            ]
        )
    }
}
