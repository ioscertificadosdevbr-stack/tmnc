import SwiftUI
import UIKit

// MARK: - Shared theme tokens

enum AppTheme {
    static let accent = DevWillTechDesign.gold
    static let pageBackground = DevWillTechDesign.background
    static let consoleBackground = DevWillTechDesign.surface
    static let pageInset: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 30
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 34
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
    static let contentCardCornerRadius: CGFloat = 20
    static let contentCardInset: CGFloat = 16
    static let contentCardPadding: CGFloat = 16
}

// MARK: - DevWillTech design system

enum DevWillTechDesign {
    private static func adaptive(dark: UIColor, light: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }

    private static func adaptiveUIColor(dark: UIColor, light: UIColor) -> UIColor {
        UIColor { traits in traits.userInterfaceStyle == .dark ? dark : light }
    }

    static let background = adaptive(
        dark: UIColor(red: 0.028, green: 0.030, blue: 0.035, alpha: 1),
        light: UIColor(red: 0.957, green: 0.953, blue: 0.929, alpha: 1)
    )
    static let surface = adaptive(
        dark: UIColor(red: 0.075, green: 0.080, blue: 0.090, alpha: 0.96),
        light: UIColor(red: 1.0, green: 0.998, blue: 0.977, alpha: 0.96)
    )
    static let elevated = adaptive(
        dark: UIColor(red: 0.125, green: 0.132, blue: 0.145, alpha: 1),
        light: UIColor(red: 0.916, green: 0.900, blue: 0.858, alpha: 1)
    )
    static let gold = adaptive(
        dark: UIColor(red: 1.0, green: 0.780, blue: 0.0, alpha: 1),
        light: UIColor(red: 0.72, green: 0.47, blue: 0.015, alpha: 1)
    )
    static let yellow = adaptive(
        dark: UIColor(red: 1.0, green: 0.839, blue: 0.0, alpha: 1),
        light: UIColor(red: 0.77, green: 0.56, blue: 0.02, alpha: 1)
    )
    static let neon = adaptive(
        dark: UIColor(red: 0.937, green: 1.0, blue: 0.0, alpha: 1),
        light: UIColor(red: 0.62, green: 0.53, blue: 0.015, alpha: 1)
    )
    static let line = adaptive(
        dark: UIColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 0.23),
        light: UIColor(red: 0.39, green: 0.29, blue: 0.04, alpha: 0.20)
    )
    static let primaryText = adaptive(
        dark: UIColor(white: 0.97, alpha: 1),
        light: UIColor(red: 0.09, green: 0.09, blue: 0.08, alpha: 1)
    )
    static let secondaryText = adaptive(
        dark: UIColor(red: 0.61, green: 0.62, blue: 0.63, alpha: 1),
        light: UIColor(red: 0.37, green: 0.36, blue: 0.32, alpha: 1)
    )
    static let premiumYellow = LinearGradient(colors: [gold, neon], startPoint: .leading, endPoint: .trailing)
    static let darkBackground = LinearGradient(colors: [background, elevated.opacity(0.82), background], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let subtleGlow = RadialGradient(colors: [gold.opacity(0.14), .clear], center: .topTrailing, startRadius: 2, endRadius: 420)

    /// Apply only presentation-level UIKit defaults so native Lists, Forms, text
    /// inputs and navigation bars share the SwiftUI theme. No app services are touched.
    static func installGlobalAppearance() {
        let accentColor = adaptiveUIColor(
            dark: UIColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 1),
            light: UIColor(red: 0.72, green: 0.47, blue: 0.015, alpha: 1)
        )
        let baseColor = adaptiveUIColor(
            dark: UIColor(red: 0.028, green: 0.030, blue: 0.035, alpha: 1),
            light: UIColor(red: 0.957, green: 0.953, blue: 0.929, alpha: 1)
        )
        let separatorColor = adaptiveUIColor(
            dark: UIColor(red: 1.0, green: 0.78, blue: 0.0, alpha: 0.16),
            light: UIColor(red: 0.39, green: 0.29, blue: 0.04, alpha: 0.16)
        )

        UITableView.appearance().backgroundColor = .clear
        UITableView.appearance().separatorColor = separatorColor
        UITableViewCell.appearance().backgroundColor = .clear
        UICollectionView.appearance().backgroundColor = .clear
        UINavigationBar.appearance().tintColor = accentColor
        UIBarButtonItem.appearance().tintColor = accentColor
        UISearchBar.appearance().tintColor = accentColor
        UISearchTextField.appearance().tintColor = accentColor
        UITextField.appearance().tintColor = accentColor
        UITextView.appearance().tintColor = accentColor
        UISwitch.appearance().onTintColor = accentColor

        let navigationAppearance = UINavigationBarAppearance()
        navigationAppearance.configureWithTransparentBackground()
        navigationAppearance.backgroundColor = baseColor.withAlphaComponent(0.94)
        navigationAppearance.shadowColor = separatorColor
        let titleFont = UIFont.systemFont(ofSize: 17, weight: .bold).fontDescriptor.withDesign(.rounded)
            .map { UIFont(descriptor: $0, size: 17) } ?? UIFont.systemFont(ofSize: 17, weight: .bold)
        let largeTitleFont = UIFont.systemFont(ofSize: 32, weight: .bold).fontDescriptor.withDesign(.rounded)
            .map { UIFont(descriptor: $0, size: 32) } ?? UIFont.systemFont(ofSize: 32, weight: .bold)
        navigationAppearance.titleTextAttributes = [
            .foregroundColor: adaptiveUIColor(
                dark: UIColor(white: 0.97, alpha: 1),
                light: UIColor(red: 0.09, green: 0.09, blue: 0.08, alpha: 1)
            ),
            .font: titleFont
        ]
        navigationAppearance.largeTitleTextAttributes = [
            .foregroundColor: adaptiveUIColor(
                dark: UIColor(white: 0.97, alpha: 1),
                light: UIColor(red: 0.09, green: 0.09, blue: 0.08, alpha: 1)
            ),
            .font: largeTitleFont
        ]
        let navigationBar = UINavigationBar.appearance()
        navigationBar.standardAppearance = navigationAppearance
        navigationBar.scrollEdgeAppearance = navigationAppearance
        navigationBar.compactAppearance = navigationAppearance
        navigationBar.compactScrollEdgeAppearance = navigationAppearance
    }
}

struct DevWillTechScreenBackdrop: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                DevWillTechDesign.darkBackground
                DevWillTechDesign.subtleGlow
                Path { path in
                    let spacing: CGFloat = 38
                    var x: CGFloat = 0
                    while x <= proxy.size.width {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: proxy.size.height))
                        x += spacing
                    }
                    var y: CGFloat = 0
                    while y <= proxy.size.height {
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: proxy.size.width, y: y))
                        y += spacing
                    }
                }
                .stroke(DevWillTechDesign.gold.opacity(0.035), lineWidth: 0.5)
                LinearGradient(
                    colors: [.clear, DevWillTechDesign.background.opacity(0.28)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct AppCardBorder: View {
    var body: some View {
        RoundedRectangle(
            cornerRadius: AppTheme.contentCardCornerRadius,
            style: .continuous
        )
        .strokeBorder(
            LinearGradient(
                colors: [DevWillTechDesign.gold.opacity(0.30), DevWillTechDesign.line.opacity(0.42)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            lineWidth: 0.8
        )
        .accessibilityHidden(true)
    }
}

struct AppRowIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent
    var symbolSize: CGFloat = AppTheme.rowIconSize
    var frameSize: CGFloat = AppTheme.rowIconFrame

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(tint.opacity(0.13))
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(tint.opacity(0.24), lineWidth: 0.8)
            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
        }
        .frame(width: frameSize, height: frameSize)
        .shadow(color: tint.opacity(0.10), radius: 7)
        .accessibilityHidden(true)
    }
}

struct AppSearchField: View {
    @Binding var text: String
    let prompt: String
    let clearLabel: String

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(AppTheme.accent)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(
            DevWillTechDesign.surface,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(DevWillTechDesign.line.opacity(0.75), lineWidth: 0.8)
        }
        .padding(.horizontal, AppTheme.pageInset)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AppLogo: View {
    var size: CGFloat = 44

    var body: some View {
        Group {
            if let icon = UIImage(named: "AppIcon60x60")
                ?? Bundle.main.path(forResource: "AppIcon60x60@2x", ofType: "png").flatMap(UIImage.init(contentsOfFile:))
                ?? UIImage(named: "AppIcon") {
                Image(uiImage: icon)
                    .resizable()
                    .scaledToFill()
            } else {
                DevWillTechCharacterMark(size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }
}

struct DevWillTechCharacterMark: View {
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(DevWillTechDesign.elevated)
            Image(systemName: "person.fill")
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(
                    LinearGradient(
                        colors: [DevWillTechDesign.neon, DevWillTechDesign.gold],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .shadow(color: DevWillTechDesign.gold.opacity(0.58), radius: size * 0.10)
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .strokeBorder(DevWillTechDesign.gold.opacity(0.48), lineWidth: max(0.8, size * 0.025))
        }
        .frame(width: size, height: size)
        .shadow(color: DevWillTechDesign.gold.opacity(0.16), radius: size * 0.12)
        .accessibilityHidden(true)
    }
}

private struct DevWillTechPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .shadow(color: configuration.isPressed ? tint.opacity(0.28) : .clear, radius: 12)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct DevWillTechPrimaryButton: View {
    let title: String
    var systemImage: String?
    var tint: Color = DevWillTechDesign.gold
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage ?? "")
                .labelStyle(.titleAndIcon)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(Color.black)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(tint, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .stroke(Color.white.opacity(0.25), lineWidth: 0.8)
                }
        }
        .buttonStyle(DevWillTechPressStyle(tint: tint))
        .accessibilityHint("Ativa esta ação")
    }
}

struct DevWillTechSecondaryButton: View {
    let title: String
    var systemImage: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage ?? "")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(DevWillTechDesign.primaryText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(DevWillTechDesign.surface, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(DevWillTechDesign.line, lineWidth: 1))
        }
        .buttonStyle(DevWillTechPressStyle(tint: DevWillTechDesign.gold))
    }
}

struct DevWillTechGlassCard<Content: View>: View {
    let content: Content
    var padding: CGFloat = 16

    init(padding: CGFloat = 16, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .background(DevWillTechDesign.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [DevWillTechDesign.gold.opacity(0.30), DevWillTechDesign.line.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: 0.9
                    )
            }
            .shadow(color: DevWillTechDesign.gold.opacity(0.06), radius: 16, y: 7)
    }
}

struct DevWillTechNavigationItem: Identifiable, Equatable {
    let id: String
    let title: String
    let systemImage: String
    var usesCharacterMark: Bool = false
}

struct DevWillTechNavigationBar: View {
    let items: [DevWillTechNavigationItem]
    @Binding var selection: String
    let onSelect: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsingItemID: String?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                Button {
                    let changed = selection != item.id
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.30)) {
                        selection = item.id
                        pulsingItemID = changed ? item.id : nil
                    }
                    onSelect(item.id)
                    guard changed, !reduceMotion else { return }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
                        guard pulsingItemID == item.id else { return }
                        withAnimation(.easeOut(duration: 0.22)) { pulsingItemID = nil }
                    }
                } label: {
                    VStack(spacing: 5) {
                        Group {
                            if item.usesCharacterMark {
                                Image(systemName: "person.fill")
                                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                                    .foregroundStyle(selection == item.id ? DevWillTechDesign.neon : DevWillTechDesign.gold)
                                    .accessibilityHidden(true)
                            } else {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                                    .foregroundStyle(selection == item.id ? DevWillTechDesign.neon : DevWillTechDesign.gold)
                            }
                        }
                        .frame(height: 22)
                        Text(item.title)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(selection == item.id ? DevWillTechDesign.primaryText : DevWillTechDesign.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background {
                        Capsule()
                            .fill(selection == item.id ? DevWillTechDesign.elevated : .clear)
                        if selection == item.id {
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color(red: 0.91, green: 0.16, blue: 0.10), DevWillTechDesign.gold],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    lineWidth: 1.2
                                )
                                .shadow(color: DevWillTechDesign.gold.opacity(0.40), radius: pulsingItemID == item.id ? 9 : 4)
                        }
                        if pulsingItemID == item.id {
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color(red: 0.96, green: 0.23, blue: 0.14).opacity(0.82), DevWillTechDesign.gold.opacity(0.9)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    lineWidth: 1.6
                                )
                                .scaleEffect(1.06)
                                .opacity(0.70)
                        }
                    }
                    .scaleEffect(pulsingItemID == item.id && !reduceMotion ? 1.03 : 1)
                }
                .buttonStyle(DevWillTechPressStyle(tint: DevWillTechDesign.gold))
                .accessibilityLabel(item.title)
                .accessibilityAddTraits(selection == item.id ? .isSelected : [])
            }
        }
        .padding(6)
        .background(DevWillTechDesign.surface, in: Capsule())
        .overlay(Capsule().stroke(DevWillTechDesign.line, lineWidth: 1))
        .shadow(color: DevWillTechDesign.gold.opacity(0.08), radius: 14, y: 5)
    }
}

struct DevWillTechStatusIndicator: View {
    let title: String
    var active = true

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(active ? DevWillTechDesign.neon : DevWillTechDesign.secondaryText)
                .frame(width: 6, height: 6)
                .shadow(color: active ? DevWillTechDesign.neon.opacity(0.75) : .clear, radius: 5)
            Text(title.uppercased())
                .font(.system(size: 9, weight: .bold, design: .monospaced))
        }
        .foregroundStyle(DevWillTechDesign.primaryText)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(DevWillTechDesign.surface, in: Capsule())
        .overlay(Capsule().stroke(DevWillTechDesign.line.opacity(0.75), lineWidth: 0.8))
        .accessibilityLabel(active ? "Estado: \(title)" : "Estado inativo: \(title)")
    }
}

struct DevWillTechAnimatedProgress: View {
    let progress: Double
    var tint: Color = DevWillTechDesign.gold
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DevWillTechDesign.secondaryText.opacity(0.18))
                Capsule()
                    .fill(LinearGradient(colors: [tint, DevWillTechDesign.neon], startPoint: .leading, endPoint: .trailing))
                    .frame(width: proxy.size.width * min(max(progress, 0), 1))
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: progress)
        }
        .frame(height: 6)
        .accessibilityValue("\(Int(min(max(progress, 0), 1) * 100)) por cento")
    }
}

struct DevWillTechSectionHeader: View {
    let title: String
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .tracking(1.6)
            Rectangle()
                .fill(DevWillTechDesign.line.opacity(0.65))
                .frame(height: 1)
                .frame(maxWidth: 34)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            if let count {
                Text(String(format: "%02d", count))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
            }
        }
        .foregroundStyle(DevWillTechDesign.secondaryText)
    }
}

struct DevWillTechInteractiveIcon: View {
    let systemName: String
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .bold, design: .rounded))
                .foregroundStyle(DevWillTechDesign.gold)
                .frame(width: 38, height: 38)
                .background(DevWillTechDesign.surface, in: Circle())
                .overlay(Circle().stroke(DevWillTechDesign.line, lineWidth: 0.9))
        }
        .buttonStyle(DevWillTechPressStyle(tint: DevWillTechDesign.gold))
        .accessibilityLabel(accessibilityLabel)
    }
}
