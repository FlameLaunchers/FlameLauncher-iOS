import SwiftUI

/// 모드 로더 선택 시트. 안드로이드 `LoaderSelectDialog` 이식.
///
/// 로더를 고르면 그 로더의 빌드 목록을 가져와 두 번째 단계로 넘어간다.
/// (안드로이드는 로더마다 별도 다이얼로그 분기였지만, 목록을 가져오는 함수만 다르고
///  UI 는 같아서 `LoaderAPI.builds(for:)` 하나로 합쳤다.)
struct LoaderSelectSheet: View {
    let version: VersionEntry
    let onLaunch: (ModLoader, String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var loader: ModLoader?
    @State private var builds: [LoaderBuild] = []
    @State private var isLoading = false

    var body: some View {
        // 첫 단계에서는 시트를 닫고, 빌드 목록에서는 로더 고르기로 돌아간다.
        PixelScreen(loader == nil ? "MC \(version.id)" : loader!.displayName, closes: loader == nil,
                    onBack: loader == nil ? nil : { loader = nil; builds = [] }) {
            if let loader { buildList(loader) } else { loaderList }
        }
        .presentationDetents([.medium, .large])
        .presentationCornerRadius(0)
    }

    private var loaderList: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(ModLoader.allCases) { item in
                    Button {
                        if item == .vanilla {
                            onLaunch(.vanilla, nil)
                        } else {
                            loader = item
                            Task { await loadBuilds(item) }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Image(item.iconAsset).resizable().scaledToFit()
                                .frame(width: 32, height: 32)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.displayName)
                                    .font(.flame(size: 15, weight: .bold))
                                    .foregroundStyle(FlameColor.textMain)
                                Text(item.summary)
                                    .font(.flame(size: 11))
                                    .foregroundStyle(FlameColor.textSub)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            PixelIcon.forward.view(12)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .pixelBox(.row(selected: false))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func buildList(_ loader: ModLoader) -> some View {
        if isLoading {
            PixelSpinner()
        } else if builds.isEmpty {
            VStack(spacing: 8) {
                PixelIcon.warning.view(36)
                Text(String(localized: "MC \(version.id) 용 \(loader.displayName) 빌드가 없어요"))
                    .font(.flame(size: 13)).foregroundStyle(FlameColor.textSub)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(builds) { build in
                        Button { onLaunch(loader, build.version) } label: {
                            HStack {
                                Text(build.version)
                                    .font(.flame(size: 13, weight: .medium))
                                    .foregroundStyle(FlameColor.textMain)
                                if build.recommended {
                                    PixelTag(text: Text("추천"), color: FlameColor.primary)
                                } else if !build.stable {
                                    PixelTag(text: Text(verbatim: "beta"), color: FlameColor.tagSnapshot)
                                }
                                Spacer()
                                PixelIcon.download.view(12)
                            }
                            .padding(.horizontal, 14).padding(.vertical, 11)
                            .pixelBox(.row(selected: false))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
        }
    }

    private func loadBuilds(_ loader: ModLoader) async {
        isLoading = true
        builds = await LoaderAPI.builds(for: loader, mcVersion: version.id)
        isLoading = false
    }
}
