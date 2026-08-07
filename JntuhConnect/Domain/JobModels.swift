import Foundation

enum JobType: String, Codable, CaseIterable, Identifiable, Sendable {
    case intern = "INTERN"
    case fullTime = "FULL_TIME"
    case partTime = "PART_TIME"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .intern: "Internship"
        case .fullTime: "Full time"
        case .partTime: "Part time"
        }
    }
}

enum CompanyType: String, Codable, CaseIterable, Identifiable, Sendable {
    case product = "PRODUCT"
    case service = "SERVICE"
    case other = "OTHER"

    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct JobsResponse: Decodable, Sendable {
    let page: Int
    let pageSize: Int
    let count: Int
    let hasMore: Bool
    let jobs: [Job]
}

struct Job: Decodable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let description: String
    let company: String
    let companyCanonical: String?
    let companyType: CompanyType
    let isProductBased: Bool
    let isFresher: Bool
    let companyLogo: String?
    let type: JobType
    let experience: String?
    let experienceMin: Int?
    let experienceMax: Int?
    let salary: String?
    let tags: [String]
    let applicationURLString: String?
    let isRemote: Bool
    let eligibilityScope: String?
    let postedAt: String?
    let source: String
    let locations: [String]

    var displayCompany: String {
        let canonical = companyCanonical?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return canonical.isEmpty ? company : canonical
    }

    var displayLocation: String {
        let values = locations.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return values.isEmpty ? "India" : values.joined(separator: ", ")
    }

    var applicationURL: URL? {
        guard let applicationURLString,
              let url = URL(string: applicationURLString),
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return url
    }

    var experienceLabel: String {
        if type == .intern { return "Students & graduates" }
        if experienceMin != nil || experienceMax != nil {
            let minimum = experienceMin ?? 0
            if let experienceMax, experienceMax != minimum { return "\(minimum)–\(experienceMax) years" }
            return minimum == 0 ? "Freshers" : "\(minimum)+ years"
        }
        if let experience, !experience.isEmpty { return experience }
        return "Freshers"
    }

    enum CodingKeys: String, CodingKey {
        case id, title, description, company, companyCanonical, companyType, isProductBased, isFresher
        case companyLogo, type, experience, experienceMin, experienceMax, salary, tags
        case applicationURLString = "applicationUrl"
        case isRemote, eligibilityScope, postedAt, source, locations
    }
}
