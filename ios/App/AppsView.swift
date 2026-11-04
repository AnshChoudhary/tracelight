import SwiftUI

struct AppsView: View {
    @EnvironmentObject var store: Store
    @State private var filter = 0
    @State private var query = ""

    private var items: [AppItem] {
        var list = store.apps
        if filter == 1 { list = list.filter { ($0.score ?? 100) < 55 && $0.card != nil } }
        if filter == 2 { list = list.filter { $0.card == nil } }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty { list = list.filter { $0.name.lowercased().contains(q) } }
        return list
    }

    var body: some View {
        NavigationStack(path: $store.appsPath) {
            Page(title: "Apps", subtitle: "The apps you actually use, recognised from their lookups.") {
                SearchField(placeholder: "Search your apps", text: $query)
                Segmented(labels: ["All", "High risk", "In review"], index: $filter)
                if items.isEmpty {
                    Text(query.isEmpty ? (store.useDemo ? "No apps here." : "No apps seen yet. Turn protection on and use your phone.") : "No apps match “\(query)”.")
                        .font(.system(size: 15)).foregroundColor(T.text2).frame(maxWidth: .infinity).card()
                } else {
                    ListCard {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, a in
                            if i > 0 { Hairline() }
                            if a.card != nil { AppRow(app: a) } else { pendingRow(a) }
                        }
                    }
                }
                HStack(spacing: 4) {
                    Text("Apps that stay offline never show up.").foregroundColor(T.text2)
                    LinkButton(title: "Add one by hand") { store.sheet = .add }
                }
                .font(.system(size: 12.5)).frame(maxWidth: .infinity).padding(.top, 22)
            }
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { CircleIcon(system: "plus", label: "Add an app") { store.sheet = .add } } }
            .navigationDestination(for: Screen.self) { ScreenRouter(screen: $0) }
        }
    }

    private func pendingRow(_ a: AppItem) -> some View {
        HStack(spacing: 14) {
            Mono(letter: a.letter, color: a.color)
            VStack(alignment: .leading, spacing: 2) {
                Text(a.name).font(.system(size: 17))
                Text(store.useDemo || a.seen != nil ? "Reviewing now · seen \(a.seen ?? "just now")" : "Detected. Review not ready.")
                    .font(.system(size: 13)).foregroundColor(T.text2)
            }
            Spacer()
            ProgressView().accessibilityLabel("In review")
        }
        .rowFrame()
    }
}

struct AddAppSheet: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    private var items: [CatalogueApp] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return store.catalogue.filter { q.isEmpty || $0.name.lowercased().contains(q) }
    }
    var body: some View {
        SheetScaffold(title: "Add an app") {
            Text("Apps that stay offline never show up from lookups. Find them here instead.").font(.system(size: 15)).foregroundColor(T.text2).padding(.bottom, 14)
            SearchField(placeholder: "Search all apps", text: $query)
            if items.isEmpty {
                Text("No match. Try another name.").foregroundColor(T.text2).frame(maxWidth: .infinity).padding(20)
            } else {
                ListCard {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Hairline() }
                        Button { store.addApp(c) } label: {
                            HStack(spacing: 14) {
                                Mono(letter: c.letter, color: c.color)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.name).font(.system(size: 17)).foregroundColor(T.ink)
                                    Text("iPhone and Android versions paired").font(.system(size: 13)).foregroundColor(T.text2)
                                }
                                Spacer()
                                Text("Add").font(.system(size: 15, weight: .semibold)).foregroundColor(T.ink)
                                    .padding(.horizontal, 14).frame(height: 34).background(Capsule().fill(T.soft2))
                            }.rowFrame()
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// Sheet content wrapper: a title, a close button and a scrolling body.
struct SheetScaffold<Content: View>: View {
    @EnvironmentObject var store: Store
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title).font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { store.sheet = nil } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundColor(T.text2)
                        .frame(width: 30, height: 30).background(Circle().fill(T.soft2))
                }.accessibilityLabel("Close")
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
        .background(T.bg.ignoresSafeArea())
    }
}
