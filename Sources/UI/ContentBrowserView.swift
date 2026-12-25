import SwiftUI

/// 모드/모드팩/리소스팩/셰이더/맵 탐색. 안드로이드 `ContentPackBrowserScreen` 이식.
///
/// 상단: 소스(CurseForge/Modrinth) 세그먼트 + 종류 탭 + 검색창
/// 목록: 로고 · 이름 · 요약 · 다운로드 수
struct ContentBrowserView: View {
    @Environment(LauncherModel.self) private var launcher

    // 키가 있으면 CurseForge 를 기본으로 연다 — 모드팩이 훨씬 많다.
    @State private var source: ContentSource = CurseForgeAPI.isConfigured ? .curseforge : .modrinth
    @State private var type: ContentType = .modpack
    @State private var query = ""
    @State private var items: [ContentItem] = []
    @State private var isLoading = false
    @State private var showCaution = false
    @State private var searchTask: Task<Void, Never>?

    var body: some View {
        PixelScreen(String(localized: "추가 콘텐츠")) {
            VStack(spacing: 0) {
                filters
                list
            }
        }
        .task { await search() }
        .onChange(of: source) { _, new in
            // 소스를 바꿨는데 그 소스에 없는 탭이면(Modrinth 의 맵) 되돌린다.
            if !ContentType.tabs(for: new).contains(type) { type = .modpack }
            scheduleSearch()
        }
        .onChange(of: type) { _, _ in
            // 모드팩은 호환성 경고를 한 번 띄운다(안드로이드와 동일).
            if type == .modpack, !AppSettingsStore.load().neverShowCautionAgain {
                showCaution = true
            }
            scheduleSearch()
        }
        .onChange(of: query) { _, _ in scheduleSearch() }
        .pixelDialog(
            Text("주의"), isPresented: $showCaution,
            message: Text("모드팩은 기기·렌더러 조합에 따라 제대로 동작하지 않을 수 있습니다."),
            buttons: [
                PixelDialogButton(title: "다시 보지 않기") {
                    var s = AppSettingsStore.load()
                    s.neverShowCautionAgain = true
                    AppSettingsStore.save(s)
                },
                PixelDialogButton(title: "이해했습니다", role: .primary),
            ]
        )
    }

    private var filters: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(ContentSource.allCases) { s in
                    choice(selected: source == s, action: { source = s }) {
                        Image(s == .curseforge ? "curseforge" : "modrinth")
                            .resizable().scaledToFit().frame(width: 16, height: 16)
                        Text(s.label + (s == .curseforge && !CurseForgeAPI.isConfigured ? " (키 없음)" : ""))
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ContentType.tabs(for: source)) { t in
                        choice(selected: type == t, action: { type = t }) {
                            t.icon.view(14)
                            Text(t.label)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                PixelIcon.search.view(16)
                TextField(String(localized: "검색"), text: $query)
                    .font(.flame(size: 13))
                    .foregroundStyle(FlameColor.textMain)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button { query = "" } label: { PixelIcon.cross.view(12) }.accessibilityLabel(Text("지우기"))
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 9)
            .pixelBox(.slot)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.black.opacity(0.35))
    }

    private func choice<Label: View>(selected: Bool, action: @escaping () -> Void,
                                     @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            HStack(spacing: 6, content: label)
                .font(.flame(size: 12, weight: .bold))
                .foregroundStyle(.white)
                .pixelShadow()
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .frame(height: 34)
                .pixelBox(.stone(selected: selected))
                .flameTappable()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var list: some View {
        if isLoading && items.isEmpty {
            Spacer(); PixelSpinner(); Spacer()
        } else if items.isEmpty {
            Spacer()
            VStack(spacing: 6) {
                (source == .curseforge && !CurseForgeAPI.isConfigured ? PixelIcon.key : .search).view(36)
                Text(source == .curseforge && !CurseForgeAPI.isConfigured
                     ? String(localized: "CurseForge API 키가 없습니다. Info.plist 의 CURSEFORGE_API_KEY 를 채워주세요.")
                     : String(localized: "검색 결과가 없어요"))
                    .font(.flame(size: 13)).foregroundStyle(FlameColor.textSub)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(items) { item in
                        Button { launcher.path.append(.contentDetail(item)) } label: {
                            ContentRow(item: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(14)
            }
        }
    }

    private func scheduleSearch() {
        // 타이핑마다 때리지 않도록 300ms 디바운스.
        searchTask?.cancel()
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            await search()
        }
    }

    private func search() async {
        isLoading = true
        items = await ContentAPI.search(source: source, query: query, type: type,
                                        gameVersion: nil, loader: nil)
        isLoading = false
    }
}

struct ContentRow: View {
    let item: ContentItem

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: item.logoURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                Image("anvil").resizable().scaledToFit().padding(8)
            }
            .frame(width: 48, height: 48)
            .clipped()
            .padding(2 * PixelBox.unit)
            .pixelBox(.slot)

            VStack(alignment: .leading, spacing: 3) {
                Text(item.name)
                    .font(.flame(size: 14, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                    .lineLimit(1)
                Text(item.summary)
                    .font(.flame(size: 11))
                    .foregroundStyle(FlameColor.textSub)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    PixelLabel(verbatim: item.downloadsLabel, icon: .download, size: 10)
                    if let author = item.author { Text("· \(author)").lineLimit(1) }
                }
                .font(.flame(size: 10))
                .foregroundStyle(FlameColor.textSub.opacity(0.8))
            }

            Spacer()
            PixelIcon.forward.view(12)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.row(selected: false))
    }
}
