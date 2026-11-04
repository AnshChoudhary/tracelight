import SwiftUI

/// "1,284" that counts up when it appears (the prototype's lightbox number).
struct CountText: View, Animatable {
    var value: Double
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(Fmt.n(Int(value.rounded()))) }
}

/// One app in a list: avatar, name, a one-line reason, grade, chevron.
struct AppRow: View {
    @EnvironmentObject var store: Store
    let app: AppItem
    var body: some View {
        Button { store.openReport(app.id) } label: {
            HStack(spacing: 14) {
                Mono(letter: app.letter, color: app.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name).font(.system(size: 17)).foregroundColor(T.ink)
                    Text(app.card?.why ?? "Review not ready").font(.system(size: 13)).foregroundColor(T.text2).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let g = app.grade { GradeGlyph(grade: g) }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundColor(T.text3)
            }
            .rowFrame()
        }
        .buttonStyle(.plain)
    }
}

/// A row that is not an app: a title, an optional subtitle and trailing content.
struct InfoRow<Trailing: View>: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(spacing: 14) {
            if let i = icon {
                Image(systemName: i).font(.system(size: 16, weight: .medium)).foregroundColor(T.ink)
                    .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(T.soft2))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 17)).foregroundColor(T.ink)
                if let s = subtitle { Text(s).font(.system(size: 13)).foregroundColor(T.text2) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .rowFrame()
    }
}

/// The "Quick wins" / "Fix it" checklist with a progress bar.
struct Checklist: View {
    @EnvironmentObject var store: Store
    let title: String
    let items: [(key: String, title: String, desc: String)]

    var body: some View {
        let done = items.filter { store.checked[$0.key] == true }.count
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(title: title, trailing: "\(done) of \(items.count) done")
            VStack(alignment: .leading, spacing: 0) {
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(T.soft2)
                        Capsule().fill(T.ok).frame(width: g.size.width * CGFloat(done) / CGFloat(max(items.count, 1)))
                    }
                }
                .frame(height: 5).padding(.bottom, 10)
                ForEach(items, id: \.key) { it in
                    Button { store.toggleFix(it.key) } label: {
                        HStack(alignment: .top, spacing: 14) {
                            let on = store.checked[it.key] == true
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 24)).foregroundColor(on ? T.ok : T.text3)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(it.title).font(.system(size: 16, weight: .semibold)).foregroundColor(on ? T.text2 : T.ink)
                                    .strikethrough(on)
                                Text(it.desc).font(.system(size: 14)).foregroundColor(T.text2).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(store.checked[it.key] == true ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: T.cardRadius, style: .continuous).fill(T.card))
        }
    }
}

/// Segmented control in the prototype's style.
struct Segmented: View {
    let labels: [String]
    @Binding var index: Int
    var body: some View {
        Picker("", selection: $index) {
            ForEach(Array(labels.enumerated()), id: \.offset) { i, l in Text(l).tag(i) }
        }
        .pickerStyle(.segmented)
        .padding(.bottom, 14)
    }
}

struct SearchField: View {
    let placeholder: String
    @Binding var text: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(T.text2)
            TextField(placeholder, text: $text).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        .padding(.horizontal, 12).frame(height: 40)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(T.soft2))
        .padding(.bottom, 14)
    }
}

/// A transient message at the bottom (the prototype's toast).
struct ToastHost: ViewModifier {
    @EnvironmentObject var store: Store
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let m = store.toastMessage {
                Text(m).font(.system(size: 15, weight: .medium)).foregroundColor(T.ink)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Capsule().fill(.ultraThinMaterial))
                    .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: store.toastMessage)
    }
}

/// Wrapping row layout for chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width && x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing; rowH = max(rowH, s.height); maxW = max(maxW, x - spacing)
        }
        return CGSize(width: maxW, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX && x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing; rowH = max(rowH, s.height)
        }
    }
}

/// A domain with its subdomain part in grey: "ad.g." + "doubleclick.net".
struct DomainText: View {
    let domain: String
    var size: CGFloat = 16
    var lines = 1
    var body: some View {
        let p = Fmt.split(domain)
        (Text(p.sub).foregroundColor(T.text2) + Text(p.root).foregroundColor(T.ink))
            .font(.system(size: size, weight: .medium)).lineLimit(lines).truncationMode(.middle)
            .fixedSize(horizontal: false, vertical: lines > 1)
    }
}
