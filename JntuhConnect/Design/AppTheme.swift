import SwiftUI

extension Color {
    static let appBackground = Color(uiColor: .systemGroupedBackground)
    static let appSurface = Color(uiColor: .secondarySystemGroupedBackground)
    static let appOutline = Color(uiColor: .separator)
    static let appGold = Color(red: 0.67, green: 0.55, blue: 0.35)
}

enum AppTheme {
    static func heroGradient(for scheme: ColorScheme) -> LinearGradient {
        let colors: [Color] = scheme == .dark
            ? [Color(red: 0.02, green: 0.025, blue: 0.03), Color(red: 0.07, green: 0.08, blue: 0.10), Color(red: 0.15, green: 0.17, blue: 0.20)]
            : [Color(red: 0.13, green: 0.14, blue: 0.15), Color(red: 0.20, green: 0.23, blue: 0.25), Color(red: 0.33, green: 0.36, blue: 0.40)]
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct AppCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            content
        }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.appSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Color.appOutline.opacity(0.45), lineWidth: 0.5)
            }
    }
}

struct AppLoadingView: View {
    let title: String
    let message: String?
    var compact = false

    init(_ title: String, message: String? = nil, compact: Bool = false) {
        self.title = title
        self.message = message
        self.compact = compact
    }

    var body: some View {
        Group {
            if compact {
                HStack(spacing: 14) {
                    BrandActivityIndicator(size: 42)
                    labels
                    Spacer(minLength: 0)
                }
            } else {
                VStack(spacing: 16) {
                    BrandActivityIndicator(size: 68)
                    labels
                        .multilineTextAlignment(.center)
                }
            }
        }
        .padding(compact ? 14 : 24)
        .frame(maxWidth: compact ? .infinity : 320, alignment: compact ? .leading : .center)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.appOutline.opacity(0.38), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.06), radius: 18, y: 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(message ?? "Please wait")
        .accessibilityIdentifier("app.loading")
    }

    private var labels: some View {
        VStack(alignment: compact ? .leading : .center, spacing: 5) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)

            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

struct AppRequestErrorView: View {
    let failure: RequestFailure
    let actionTitle: String
    let compact: Bool
    let scrollable: Bool
    let action: () -> Void

    init(
        _ failure: RequestFailure,
        actionTitle: String = "Try again",
        compact: Bool = false,
        scrollable: Bool = false,
        action: @escaping () -> Void
    ) {
        self.failure = failure
        self.actionTitle = actionTitle
        self.compact = compact
        self.scrollable = scrollable
        self.action = action
    }

    @ViewBuilder
    var body: some View {
        if scrollable {
            GeometryReader { geometry in
                ScrollView {
                    errorCard
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: max(0, geometry.size.height - 32))
                        .padding(.vertical, 16)
                }
                .scrollIndicators(.hidden)
            }
        } else {
            errorCard
        }
    }

    private var errorCard: some View {
        VStack(spacing: compact ? 14 : 18) {
            if compact {
                HStack(alignment: .top, spacing: 14) {
                    failureSymbol(size: 42)
                    labels(alignment: .leading)
                    Spacer(minLength: 0)
                }
            } else {
                failureSymbol(size: 68)
                labels(alignment: .center)
                    .multilineTextAlignment(.center)
            }

            if !failure.suggestions.isEmpty {
                recoverySuggestions
            }

            Button(actionTitle, action: action)
                .buttonStyle(.borderedProminent)
                .tint(.primary)
                .foregroundStyle(Color.appBackground)
                .frame(maxWidth: compact ? .infinity : 240)
                .accessibilityIdentifier("app.requestError.retry")
        }
        .padding(compact ? 16 : 24)
        .frame(maxWidth: compact ? .infinity : 360)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.appOutline.opacity(0.38), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.06), radius: 18, y: 8)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("app.requestError.\(String(describing: failure.kind))")
    }

    private func failureSymbol(size: CGFloat) -> some View {
        Image(systemName: failure.symbol)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(failure.kind == .offline ? Color.secondary : Color.appGold)
            .frame(width: size, height: size)
            .background(Color.appSurface, in: Circle())
            .overlay { Circle().stroke(Color.appOutline.opacity(0.45), lineWidth: 0.5) }
            .accessibilityHidden(true)
    }

    private func labels(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 6) {
            Text(failure.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .accessibilityAddTraits(.isHeader)
            Text(failure.message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var recoverySuggestions: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What you can try")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)

            ForEach(failure.suggestions, id: \.self) { suggestion in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 6, weight: .semibold))
                        .foregroundStyle(Color.appGold)
                        .accessibilityHidden(true)
                    Text(suggestion)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct BrandActivityIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion)) { timeline in
            let interval = timeline.date.timeIntervalSinceReferenceDate
            let rotation = reduceMotion ? 28 : interval.truncatingRemainder(dividingBy: 1.2) / 1.2 * 360

            ZStack {
                Circle()
                    .fill(Color.appSurface)

                Circle()
                    .stroke(Color.primary.opacity(0.08), lineWidth: 3)

                Circle()
                    .trim(from: 0.08, to: 0.74)
                    .stroke(
                        AngularGradient(
                            colors: [.appGold.opacity(0.2), .appGold, .primary, .appGold.opacity(0.2)],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 3, lineCap: .round)
                    )
                    .rotationEffect(.degrees(rotation))

                Image("AppMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.53, height: size * 0.53)
                    .clipShape(RoundedRectangle(cornerRadius: size * 0.13, style: .continuous))
            }
            .frame(width: size, height: size)
            .shadow(color: Color.appGold.opacity(0.16), radius: 10)
        }
        .frame(width: size, height: size)
    }
}

struct StatusBarScrollGlass: View {
    let height: CGFloat
    let minimumHeight: CGFloat

    init(height: CGFloat, minimumHeight: CGFloat = 55) {
        self.height = height
        self.minimumHeight = minimumHeight
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                Rectangle()
                    .fill(.clear)
                    .glassEffect(.regular, in: Rectangle())
            } else {
                Rectangle()
                    .fill(.ultraThinMaterial)
            }
        }
        // Keep the status items protected even when a container reports a zero inset.
        .frame(height: max(height, minimumHeight))
        .overlay(alignment: .bottom) {
            Divider().opacity(0.22)
        }
    }
}
