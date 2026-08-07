import SwiftUI

struct CareersView: View {
    @State private var store = CareersStore()
    @State private var selectedJob: Job?
    @State private var showsFilters = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Early-career engineering roles", systemImage: "briefcase.fill")
                        .font(.headline)
                    Text("India-eligible internships and fresher jobs from official company sources, refreshed daily.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            if store.isLoading && store.jobs.isEmpty {
                AppLoadingView(
                    "Loading opportunities",
                    message: "Checking the latest internships and fresher roles.",
                    compact: true
                )
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } else if let failure = store.failure, store.jobs.isEmpty {
                AppRequestErrorView(failure, compact: true) { Task { await store.load() } }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
            } else if store.jobs.isEmpty {
                ContentUnavailableView {
                    Label("No opportunities found", systemImage: "briefcase")
                } description: {
                    Text("Try a different search or clear one of the filters.")
                } actions: {
                    if store.activeFilterCount > 0 {
                        Button("Clear filters") { store.clearFilters() }
                    }
                }
                .listRowBackground(Color.clear)
            } else {
                if let failure = store.failure {
                    Section {
                        AppRequestErrorView(failure, actionTitle: "Refresh again", compact: true) {
                            Task { await store.load() }
                        }
                    } header: {
                        Text("Showing previously loaded opportunities")
                    }
                    .listRowBackground(Color.clear)
                }

                Section("\(store.jobs.count) opportunities loaded") {
                    ForEach(store.jobs) { job in
                        Button { selectedJob = job } label: {
                            JobRow(job: job)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Shows job details")
                        .onAppear {
                            Task { await store.loadNextPageIfNeeded(currentJob: job) }
                        }
                    }

                    if store.isLoadingMore {
                        paginationIndicator
                    } else if let failure = store.paginationFailure {
                        AppRequestErrorView(failure, compact: true) {
                            Task { await store.loadNextPage() }
                        }
                    } else if store.hasMore {
                        paginationIndicator
                            .id(store.jobs.count)
                            .onAppear {
                                Task { await store.loadNextPage() }
                            }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Careers")
        .searchable(text: $store.keyword, prompt: "Title, company, or skill")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showsFilters = true } label: {
                    Image(systemName: store.activeFilterCount == 0 ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
                }
                .accessibilityLabel("Filter jobs")
                .accessibilityValue(store.activeFilterCount == 0 ? "No filters applied" : "\(store.activeFilterCount) filters applied")
            }
        }
        .refreshable { await store.load() }
        .task(id: store.queryIdentity) {
            if !store.keyword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try? await Task.sleep(for: .milliseconds(350))
            }
            guard !Task.isCancelled else { return }
            await store.load()
        }
        .sheet(item: $selectedJob) { job in
            JobDetailView(job: job)
        }
        .sheet(isPresented: $showsFilters) {
            JobFiltersView(store: store)
        }
    }

    private var paginationIndicator: some View {
        HStack(spacing: 10) {
            Spacer()
            ProgressView()
            Text("Loading more jobs")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Loading more jobs")
    }
}

private struct JobRow: View {
    let job: Job

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                JobBadge(job.type.title, color: .accentColor)
                if job.isProductBased { JobBadge("Product company", color: .appGold) }
                Spacer(minLength: 0)
            }

            Text(job.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Text(job.displayCompany)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

            Label(job.displayLocation, systemImage: "location")
            Label(job.experienceLabel, systemImage: "graduationcap")
            Label(job.isRemote ? "Remote eligible" : "Office / hybrid", systemImage: job.isRemote ? "house" : "building.2")

            HStack {
                Text("\(job.source.capitalized) source")
                Spacer()
                if let posted = formattedJobDate(job.postedAt) { Text(posted) }
                Image(systemName: "chevron.right")
            }
            .font(.caption)
            .foregroundStyle(.tertiary)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

private struct JobDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var presentedURL: URL?
    let job: Job

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 7) {
                            JobBadge(job.type.title, color: .accentColor)
                            JobBadge(job.companyType.title + " company", color: .appGold)
                        }
                        Text(job.title).font(.title2.bold())
                        Text(job.displayCompany).font(.headline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }

                Section("Opportunity") {
                    DetailRow("Location", value: job.displayLocation, icon: "location")
                    DetailRow("Experience", value: job.experienceLabel, icon: "graduationcap")
                    DetailRow("Work style", value: job.isRemote ? "Remote eligible" : "Office / hybrid", icon: job.isRemote ? "house" : "building.2")
                    if let salary = job.salary, !salary.isEmpty {
                        DetailRow("Salary", value: salary, icon: "indianrupeesign.circle")
                    }
                    if let posted = formattedJobDate(job.postedAt) {
                        DetailRow("Posted", value: posted, icon: "calendar")
                    }
                }

                if !job.tags.filter({ !$0.isEmpty }).isEmpty {
                    Section("Skills") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(job.tags.filter { !$0.isEmpty }.prefix(8), id: \.self) {
                                    JobBadge($0, color: .secondary)
                                }
                            }
                        }
                    }
                }

                Section("About the role") {
                    Text(job.description.isEmpty ? "Open the official listing for the complete role description and eligibility details." : job.description)
                        .textSelection(.enabled)
                }

                Section {
                    if let url = job.applicationURL {
                        VStack(spacing: 12) {
                            Button { presentedURL = url } label: {
                                Label("Apply on company site", systemImage: "arrow.up.right.square")
                                    .frame(maxWidth: .infinity, minHeight: 24)
                            }
                            .buttonStyle(.borderedProminent)

                            Rectangle()
                                .fill(Color.appOutline.opacity(0.75))
                                .frame(maxWidth: .infinity)
                                .frame(height: 0.5)
                                .accessibilityHidden(true)

                            ShareLink(
                                item: url,
                                subject: Text("\(job.title) at \(job.displayCompany)"),
                                message: Text("Early-career opportunity: \(job.title)")
                            ) {
                                Label("Share job", systemImage: "square.and.arrow.up")
                                    .frame(maxWidth: .infinity, minHeight: 24)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.vertical, 4)
                    } else {
                        Text("The application link is not currently available.")
                            .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text("Source: \(job.source.capitalized). Verify eligibility and deadlines on the company site before applying.")
                }
            }
            .navigationTitle("Job details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(item: $presentedURL) { InAppBrowser(url: $0).ignoresSafeArea() }
        }
    }
}

private struct DetailRow: View {
    let label: String
    let value: String
    let icon: String

    init(_ label: String, value: String, icon: String) {
        self.label = label
        self.value = value
        self.icon = icon
    }

    var body: some View {
        LabeledContent {
            Text(value).multilineTextAlignment(.trailing)
        } label: {
            Label(label, systemImage: icon)
        }
    }
}

private struct JobBadge: View {
    let text: String
    let color: Color

    init(_ text: String, color: Color) {
        self.text = text
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(color.opacity(0.12), in: Capsule())
    }
}

private enum JobRemoteFilter: String, CaseIterable, Identifiable {
    case any = "Any"
    case remote = "Remote eligible"
    case office = "Office / hybrid"

    var id: String { rawValue }
    var value: Bool? {
        switch self {
        case .any: nil
        case .remote: true
        case .office: false
        }
    }

    init(_ value: Bool?) {
        self = value == nil ? .any : (value == true ? .remote : .office)
    }
}

private struct JobFiltersView: View {
    @Environment(\.dismiss) private var dismiss
    let store: CareersStore
    @State private var type: JobType?
    @State private var companyType: CompanyType?
    @State private var remote: JobRemoteFilter

    init(store: CareersStore) {
        self.store = store
        _type = State(initialValue: store.selectedType)
        _companyType = State(initialValue: store.selectedCompanyType)
        _remote = State(initialValue: JobRemoteFilter(store.remote))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Employment type") {
                    Picker("Employment type", selection: $type) {
                        Text("Any").tag(nil as JobType?)
                        ForEach(JobType.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Company type") {
                    Picker("Company type", selection: $companyType) {
                        Text("Any").tag(nil as CompanyType?)
                        ForEach(CompanyType.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }

                Section("Work style") {
                    Picker("Work style", selection: $remote) {
                        ForEach(JobRemoteFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        store.applyFilters(type: type, companyType: companyType, remote: remote.value)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button("Clear filters") {
                        type = nil
                        companyType = nil
                        remote = .any
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private func formattedJobDate(_ value: String?) -> String? {
    guard let value else { return nil }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let date = formatter.date(from: value)
        ?? ISO8601DateFormatter().date(from: value)
        ?? backendJobDateFormatter(fractionalSeconds: true).date(from: value)
        ?? backendJobDateFormatter(fractionalSeconds: false).date(from: value)
    guard let date else { return nil }
    return date.formatted(.relative(presentation: .named))
}

private func backendJobDateFormatter(fractionalSeconds: Bool) -> DateFormatter {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = fractionalSeconds ? "yyyy-MM-dd'T'HH:mm:ss.SSSSSS" : "yyyy-MM-dd'T'HH:mm:ss"
    return formatter
}
