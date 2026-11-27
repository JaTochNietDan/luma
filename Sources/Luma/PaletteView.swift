import SwiftUI
import LumaCore

struct PaletteView: View {
    @ObservedObject var model: PaletteModel
    @FocusState private var focused: Bool
    private let accent = Color(red: 0.55, green: 0.48, blue: 1)
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "sparkle").font(.system(size: 20, weight: .semibold)).foregroundStyle(accent)
                Text("Luma").font(.system(size: 16, weight: .bold, design: .rounded))
                Text("A little less searching. A little more doing.").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
                Text(model.demo ? "PREVIEW" : "ON YOUR MAC").font(.system(size: 9, weight: .bold, design: .monospaced)).tracking(1.2).foregroundStyle(.secondary)
            }.padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 18)
            if model.trusted || model.demo { palette } else { onboarding }
        }
        .frame(width: 680, height: 540)
        .background(.ultraThinMaterial)
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.12)))
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .onAppear { focused = true }
        .onChange(of: model.focusRevision) { _ in focused = true }
    }
    private var palette: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 22)).foregroundStyle(accent)
                TextField("Find a command, or describe what you need…", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 21)).focused($focused)
                    .onSubmit { model.execute() }
                    .accessibilityLabel("Search app commands")
                if !model.query.isEmpty {
                    Button { model.query = ""; focused = true } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Clear search")
                }
                Text("esc").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary).padding(5).background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
            }.padding(20).background(.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 18)
            HStack(spacing: 7) {
                if let icon = model.appIcon { Image(nsImage: icon).resizable().frame(width: 16, height: 16) }
                Menu {
                    ForEach(NSWorkspace.shared.runningApplications.filter {
                        $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
                    }.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }, id: \.processIdentifier) { app in
                        Button(app.localizedName ?? "Application") { model.load(app) }
                    }
                } label: {
                    Text(model.appName).fontWeight(.medium)
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Choose app: \(model.appName)")
                Text("·")
                Text(model.query.isEmpty ? "\(model.commandCount) commands" : "\(model.results.count) results").foregroundStyle(.secondary)
                Spacer()
                Button { model.favoritesOnly.toggle() } label: {
                    Label("Favorites", systemImage: model.favoritesOnly ? "star.fill" : "star")
                }.buttonStyle(.plain).foregroundStyle(model.favoritesOnly ? accent : .secondary)
                Button { model.load(model.target, forceRefresh: true) } label: { Image(systemName: "arrow.clockwise") }.buttonStyle(.plain).padding(.leading, 8).help("Refresh commands").accessibilityLabel("Refresh commands")
            }.font(.system(size: 11)).padding(.horizontal, 24).padding(.vertical, 15)
            Divider().opacity(0.5)
            if model.loading {
                VStack(spacing: 12) { ProgressView().controlSize(.small); Text("Reading menu commands…").foregroundStyle(.secondary) }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.results.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "sparkle.magnifyingglass").font(.system(size: 32)).foregroundStyle(accent)
                    Text(model.message ?? (model.favoritesOnly ? "Your favorite commands belong here" : "No commands found")).font(.system(size: 16, weight: .medium)).multilineTextAlignment(.center)
                    Text(model.favoritesOnly ? "Star a command to keep it close." : "Try a shorter phrase, a menu name, or another app.").font(.system(size: 12)).foregroundStyle(.secondary)
                }.padding(36).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 3) {
                            ForEach(Array(model.results.enumerated()), id: \.element.id) { index, result in
                                row(result, index: index).id(result.id)
                            }
                        }.padding(10)
                    }.onChange(of: model.selection) { index in
                        if model.results.indices.contains(index) {
                            proxy.scrollTo(model.results[index].id, anchor: .center)
                        }
                    }
                }
            }
            if let message = model.message, !model.results.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary).padding(8) }
            Divider().opacity(0.5)
            HStack(spacing: 12) {
                Label("navigate", systemImage: "arrow.up.arrow.down")
                Label("run command", systemImage: "return")
                Spacer()
                Button { model.semantic.toggle() } label: {
                    Label(model.semantic && model.semanticIndexing ? "Warming smart search…" : model.semantic && model.semanticAvailable ? "Smart search on" : "Fuzzy search", systemImage: "sparkles")
                }.buttonStyle(.plain).foregroundStyle(accent)
                    .help(model.semanticAvailable ? "Combine local vector similarity with fuzzy matching" : "English embeddings unavailable on this Mac; fuzzy search is active")
            }.font(.system(size: 10)).foregroundStyle(.secondary).padding(.horizontal, 24).padding(.vertical, 15)
        }
    }
    private func row(_ result: SearchResult, index: Int) -> some View {
        HStack(spacing: 12) {
            Button { model.selection = index; model.execute(result.command) } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol(result.command.path)).font(.system(size: 16)).foregroundStyle(index == model.selection ? accent : .secondary)
                        .frame(width: 34, height: 34).background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(result.command.title).font(.system(size: 13, weight: .medium))
                            if result.semantic { Image(systemName: "sparkles").font(.system(size: 10)).foregroundStyle(accent) }
                        }
                        Text(result.command.path).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(result.command.enabled ? result.command.shortcut : "Unavailable").font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(!result.command.enabled || model.isSearching)
            Button { model.toggleFavorite(result.id) } label: {
                Image(systemName: model.favorites.contains(result.id) ? "star.fill" : "star").font(.system(size: 12)).foregroundStyle(model.favorites.contains(result.id) ? accent : .secondary.opacity(0.5))
            }.buttonStyle(.plain).accessibilityLabel(model.favorites.contains(result.id) ? "Remove favorite" : "Favorite \(result.command.title)")
        }.padding(.horizontal, 12).padding(.vertical, 9)
            .background(index == model.selection ? accent.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(index == model.selection ? accent.opacity(0.2) : .clear))
            .opacity(result.command.enabled ? 1 : 0.45)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(index == model.selection ? [.isSelected] : [])
    }
    private var onboarding: some View {
        VStack(spacing: 18) {
            Image(systemName: "command.square.fill").font(.system(size: 60)).symbolRenderingMode(.hierarchical).foregroundStyle(accent)
            Text("Every menu. One shortcut.").font(.system(size: 29, weight: .semibold, design: .rounded))
            Text("Find the command you know is in there somewhere.\nPress ⌃⌥Space in any app, type a few words, and hit Return.")
                .font(.system(size: 14)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(5)
            VStack(alignment: .leading, spacing: 12) {
                Label("Allow Accessibility so Luma can read and click app menus.", systemImage: "hand.raised")
                Label("Search stays on your Mac. No account. No cloud.", systemImage: "lock.shield")
            }.font(.system(size: 12)).padding(18).background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Button("Enable Accessibility") { model.requestAccess() }.buttonStyle(.borderedProminent).tint(accent)
                Button("I’ve enabled it") { model.load(model.target) }.buttonStyle(.bordered)
            }
            Text("In System Settings, enable Luma, then return here.").font(.system(size: 11)).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 20)
    }
    private func symbol(_ path: String) -> String {
        if path.contains("File") { return "doc" }
        if path.contains("Edit") { return "pencil.line" }
        if path.contains("View") { return "sidebar.left" }
        if path.contains("Window") { return "macwindow" }
        return "command"
    }
}
