import SwiftUI

/// Design tokens from the prototype: a neutral system with two semantic accents.
/// Ink and greys carry everything. Green only ever means "you're protected". Red only ever means "act on this".
enum T {
    static let bg = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let text2 = Color(uiColor: .secondaryLabel)
    static let text3 = Color(uiColor: .tertiaryLabel)
    static let line = Color(uiColor: .separator)

    private static func dyn(_ light: UIColor, _ dark: UIColor) -> Color {
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
    private static func grey(_ a: CGFloat) -> UIColor { return UIColor(red: 120 / 255, green: 120 / 255, blue: 128 / 255, alpha: a) }
    static let soft1 = dyn(grey(0.08), grey(0.18))
    static let soft2 = dyn(grey(0.14), grey(0.26))
    static let soft3 = dyn(grey(0.26), grey(0.40))

    static let ok = Color(uiColor: .systemGreen)
    static let okInk = dyn(UIColor(red: 36 / 255, green: 138 / 255, blue: 61 / 255, alpha: 1), UIColor(red: 48 / 255, green: 209 / 255, blue: 88 / 255, alpha: 1))
    static let bad = Color(uiColor: .systemRed)
    static let badInk = dyn(UIColor(red: 215 / 255, green: 0, blue: 21 / 255, alpha: 1), UIColor(red: 1, green: 105 / 255, blue: 97 / 255, alpha: 1))
    static let badSoft = dyn(UIColor(red: 1, green: 59 / 255, blue: 48 / 255, alpha: 0.10), UIColor(red: 1, green: 69 / 255, blue: 58 / 255, alpha: 0.16))
    static let ink = Color(uiColor: .label)
    static let onInk = Color(uiColor: .systemBackground)
    static let cardRadius: CGFloat = 26
}

/// A grade badge. Fill deepens with risk; only D and F are red (the prototype's rule).
struct GradeGlyph: View {
    let grade: String
    var size: CGFloat = 36

    private var radius: CGFloat { return size * 0.3 }
    private var fill: Color {
        switch grade {
        case "B": return T.soft2
        case "C": return T.soft3
        case "D": return T.badSoft
        case "F": return T.bad
        default: return .clear
        }
    }
    private var ink: Color { return grade == "F" ? .white : (grade == "D" ? T.badInk : T.ink) }

    var body: some View {
        Text(grade)
            .font(.system(size: size * 0.55, weight: .bold).monospacedDigit())
            .foregroundColor(ink)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(grade == "A" ? T.text3 : .clear, lineWidth: 1.5))
            .accessibilityLabel("Grade \(grade)")
    }
}

/// App avatar: a coloured letter (no logos, no store assets).
struct Mono: View {
    let letter: String
    let color: String
    var size: CGFloat = 44
    var body: some View {
        Text(letter)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(Color(hex: color)))
            .accessibilityHidden(true)
    }
}

struct CardStyle: ViewModifier {
    var padding: CGFloat = 20
    func body(content: Content) -> some View {
        content.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
    }
}
extension View {
    func card(_ padding: CGFloat = 20) -> some View { modifier(CardStyle(padding: padding)) }
}

struct SectionLabel: View {
    let title: String
    var trailing: String? = nil
    var body: some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(T.text2)
            Spacer()
            if let t = trailing { Text(t).font(.system(size: 13)).foregroundColor(T.text2) }
        }
        .padding(.top, 28).padding(.bottom, 8).padding(.horizontal, 4)
        .id("sec:\(title)")
    }
}

/// The rounded list container used throughout (rows separated by hairlines).
struct ListCard<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
            .clipShape(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous))
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(T.line.opacity(0.5)).frame(height: 0.5).padding(.leading, 16) }
}

struct PrimaryButton: View {
    let title: String
    var icon: String? = nil
    var secondary = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let i = icon { Image(systemName: i) }
                Text(title).font(.system(size: 17, weight: .semibold))
            }
            .foregroundColor(secondary ? T.ink : T.onInk)
            .frame(maxWidth: .infinity).frame(height: 52)
            .background(Capsule().fill(secondary ? T.soft2 : T.ink))
        }
        .buttonStyle(.plain)
    }
}

struct LinkButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) { Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(T.ink) }.buttonStyle(.plain)
    }
}

struct Pill: View {
    let text: String
    var icon: String? = nil
    var stop = false
    var body: some View {
        HStack(spacing: 5) {
            if let i = icon { Image(systemName: i).font(.system(size: 11, weight: .bold)) }
            Text(text).font(.system(size: 12, weight: .semibold))
        }
        .foregroundColor(stop ? T.okInk : T.text2)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(stop ? T.ok.opacity(0.16) : T.soft2))
    }
}

/// Large-title page scaffold: the title scrolls with the content (like the prototype's iOS pages).
/// Pushed pages (report cards) pass largeTitle: false and show the title in the bar, as the prototype does.
struct Page<Content: View>: View {
    @EnvironmentObject var store: Store
    let title: String
    var subtitle: String? = nil
    var largeTitle = true
    @ViewBuilder let content: Content
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if largeTitle {
                        Text(title).font(.system(size: 34, weight: .bold)).tracking(-0.8).padding(.horizontal, 4)
                        if let s = subtitle { Text(s).font(.system(size: 15)).foregroundColor(T.text2).padding(.horizontal, 4).padding(.top, 2) }
                        Color.clear.frame(height: 18)
                    }
                    content
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 40)
            }
            .onAppear {
                // `-scroll "sec:<section title>"` jumps to a section (used for review screenshots)
                if let target = store.launch.scroll {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(target, anchor: .top) }
                }
            }
        }
        .background(T.bg.ignoresSafeArea())
        .navigationTitle(largeTitle ? "" : title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A card's circular glass-style toolbar button.
struct CircleIcon: View {
    let system: String
    var badge = false
    let label: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: system).font(.system(size: 16, weight: .semibold)).foregroundColor(T.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(.ultraThinMaterial))
                .overlay(alignment: .topTrailing) { if badge { Circle().fill(T.bad).frame(width: 9, height: 9).offset(x: -3, y: 3) } }
        }
        .accessibilityLabel(label)
    }
}

/// The prototype's switch: green when on.
struct TLSwitch: View {
    @Binding var isOn: Bool
    var body: some View {
        Toggle("", isOn: $isOn).labelsHidden().tint(T.ok)
    }
}

extension View {
    /// Pad a row to the prototype's 64pt minimum height.
    func rowFrame() -> some View { padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 64) }
}
