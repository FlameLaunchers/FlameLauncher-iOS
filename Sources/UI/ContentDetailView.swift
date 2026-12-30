import SwiftUI

/// 콘텐츠 상세 + 설치. 안드로이드 `ContentPackDetailScreen` 이식.
struct ContentDetailView: View {
    let item: ContentItem

    @Environment(LauncherModel.self) private var launcher
    @Environment(\.dismiss) private var dismiss

    @State private var description: String?
    /// 상세 위쪽에 넘겨 보는 스크린샷. 안드로이드 상세 화면과 같은 자리다.
    @State private var screenshots: [URL] = []
    @State private var files: [ContentFile] = []
    @State private var isLoading = true
    @State private var progress = DownloadProgress()
    @State private var targetInstanceId: String?
    @State private var result: String?
    /// 대상 인스턴스에 맞지 않는 빌드까지 보여줄지. 기본은 끔.
    @State private var showAllVersions = false

    private var instances: [InstanceMeta] { InstanceStore.shared.instances }
    /// 설치 대상. 목록을 어느 버전으로 거를지도 이걸로 정한다.
    private var target: InstanceMeta? {
        targetInstanceId.flatMap { InstanceStore.shared.loadMeta(id: $0) }
    }
    /// 모드팩이면 새 인스턴스를 만들고, 나머지는 기존 인스턴스에 넣는다.
    ///
    /// ⚠️ 파일 확장자로 가리면 안 된다 — 셰이더·리소스팩·맵도 전부 `.zip` 이라
    ///    모드팩으로 오인돼 "modrinth.index.json / manifest.json" 오류로 설치가 막혔다.
    private var isPack: Bool { item.type == .modpack }
    /// 이 팩의 설치가 진행 중이면 그 상태.
    private var packJob: PackInstall? {
        launcher.packInstall.flatMap { $0.itemId == item.id ? $0 : nil }
    }

    var body: some View {
        PixelScreen(item.name) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header

                    if !screenshots.isEmpty { gallery }

                    if let job = packJob {
                        // 창을 숨겼을 때 — 누르면 다시 연다.
                        Button { job.isHidden = false } label: {
                            ProgressRow(progress: job.progress, fraction: job.fraction)
                                .padding(.vertical, 4).flameTappable()
                        }
                        .buttonStyle(.plain)
                    } else if progress.isActive {
                        ProgressRow(progress: progress).padding(.vertical, 4)
                    }

                    if !isPack && !instances.isEmpty { targetPicker }

                    filesSection

                    if let description, !description.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("설명").font(.flame(size: 14, weight: .bold))
                                .foregroundStyle(FlameColor.textMain)
                            // 서버가 주는 건 마크다운(Modrinth) 또는 HTML(CurseForge)이다.
                            // 안드로이드는 WebView 로 띄웠지만, 여기서는 태그를 걷어내고
                            // 본문만 보여준다 — 상세 화면에서 필요한 건 결국 글이다.
                            Text(Self.plainText(description))
                                .font(.flame(size: 12))
                                .foregroundStyle(FlameColor.textSub)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .pixelBox(.panel)
                    }
                }
                .padding(14)
            }

        }
        .overlay { if isLoading { PixelSpinner(size: 30) } }
        .overlay { if let job = packJob, !job.isHidden { PackInstallView(job: job) } }
        .task { await load() }
        .onChange(of: targetInstanceId) { _, _ in Task { await reloadFiles() } }
        .onChange(of: showAllVersions) { _, _ in Task { await reloadFiles() } }
        .pixelDialog(Text("설치"),
                     isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } }),
                     message: Text(result ?? ""), buttons: [PixelDialogButton(title: "확인")])
    }

    /// 스크린샷 가로 스크롤. 사진이 없으면 아예 그리지 않는다.
    private var gallery: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(screenshots, id: \.self) { url in
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().aspectRatio(contentMode: .fill)
                        case .failure:
                            // 못 받은 사진은 자리만 비워 둔다 — 목록이 밀리지 않게.
                            FlameColor.bgSurface
                        default:
                            ZStack { FlameColor.bgSurface; PixelSpinner() }
                        }
                    }
                    .frame(width: Sizing.isCompact ? 200 : 280, height: Sizing.isCompact ? 112 : 158)
                    .clipped()
                    .overlay(Rectangle().strokeBorder(.black, lineWidth: PixelBox.unit))
                }
            }
        }
        .frame(height: Sizing.isCompact ? 112 : 158)
    }

    private var header: some View {
        HStack(spacing: 14) {
            AsyncImage(url: item.logoURL) { $0.resizable().scaledToFill() } placeholder: {
                Image("anvil").resizable().scaledToFit().padding(10)
            }
            .frame(width: 64, height: 64)
            .clipped()
            .padding(2 * PixelBox.unit)
            .pixelBox(.slot)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.name).font(.flame(size: 17, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                PixelLabel(verbatim: "\(item.downloadsLabel) · \(item.source.label)", icon: .download, size: 10)
                    .font(.flame(size: 11)).foregroundStyle(FlameColor.textSub)
                Text(item.summary).font(.flame(size: 12))
                    .foregroundStyle(FlameColor.textSub).lineLimit(3)
            }
            Spacer()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.panel)
    }

    private var targetPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("설치할 인스턴스").font(.flame(size: 13, weight: .bold))
                .foregroundStyle(FlameColor.textMain)
            Menu {
                Picker("인스턴스", selection: $targetInstanceId) {
                    ForEach(instances) { Text($0.name).tag(Optional($0.id)) }
                }
            } label: {
                HStack {
                    Text(target?.name ?? "").font(.flame(size: 13, weight: .bold)).foregroundStyle(.white).pixelShadow()
                    Spacer()
                    PixelIcon.more.view(14)
                }
                .padding(.horizontal, 12).frame(height: 40)
                .pixelBox(.stone(selected: false))
                .flameTappable()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.panel)
    }

    private var filesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("버전 (\(files.count))").font(.flame(size: 13, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                Spacer()
                if !isPack, let target {
                    Toggle(isOn: $showAllVersions) {
                        Text("모든 버전")
                            .font(.flame(size: 11)).foregroundStyle(FlameColor.textSub)
                    }
                    .toggleStyle(PixelToggleStyle())
                    .fixedSize()
                    .help("\(target.mcVersion) 이외의 빌드도 보여줍니다")
                }
            }

            if !isPack, !showAllVersions, let target {
                Text("\(target.mcVersion)\(target.loaderType.map { " · " + $0 } ?? "") 에 맞는 빌드만 보여줍니다")
                    .font(.flame(size: 10)).foregroundStyle(FlameColor.textSub)
            }

            if files.isEmpty && !isLoading {
                Text(showAllVersions || isPack
                     ? String(localized: "설치 가능한 파일이 없어요")
                     : String(localized: "이 인스턴스에 맞는 빌드가 없어요 — '모든 버전' 을 켜면 전부 보입니다"))
                    .font(.flame(size: 12)).foregroundStyle(FlameColor.textSub)
            }

            ForEach(files.prefix(20)) { file in
                Button { Task { await install(file) } } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(file.displayName)
                                .font(.flame(size: 12, weight: .medium))
                                .foregroundStyle(FlameColor.textMain)
                                .lineLimit(1)
                            Text(file.gameVersions.prefix(4).joined(separator: ", "))
                                .font(.flame(size: 10)).foregroundStyle(FlameColor.textSub)
                                .lineLimit(1)
                        }
                        Spacer()
                        PixelIcon.download.view(14)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .pixelBox(.slot)
                }
                .buttonStyle(.plain)
                .disabled(progress.isActive || launcher.packInstall != nil)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.panel)
    }

    /// 대상 인스턴스에 맞는 빌드만 남기는 필터.
    ///
    /// ⚠️ 이게 없으면 목록 맨 위가 **최신 마인크래프트용**이다. 실제로 1.21.1 인스턴스에
    ///    Iris 1.11.3+mc26.1.2 가 깔려서 Fabric 이 "Mod resolution failed" 로 거부했다.
    ///    로더는 **모드에만** 건다 — 리소스팩/셰이더의 loaders 는 minecraft·iris 라서
    ///    fabric 으로 거르면 결과가 통째로 사라진다.
    private var versionFilter: (gameVersion: String?, loader: String?) {
        guard !isPack, !showAllVersions, let target else { return (nil, nil) }
        return (target.mcVersion, item.type == .mod ? target.loaderType : nil)
    }

    private func load() async {
        isLoading = true
        // 대상이 정해져야 목록을 거를 수 있다 — 조회 전에 고른다.
        targetInstanceId = targetInstanceId ?? instances.first?.id
        let filter = versionFilter
        async let desc = ContentAPI.description(item)
        async let shots = ContentAPI.screenshots(item)
        async let list = ContentAPI.files(item, gameVersion: filter.gameVersion,
                                          loader: filter.loader)
        (description, screenshots, files) = await (desc, shots, list)
        isLoading = false
    }

    private func reloadFiles() async {
        isLoading = true
        let filter = versionFilter
        files = await ContentAPI.files(item, gameVersion: filter.gameVersion,
                                       loader: filter.loader)
        isLoading = false
    }

    private func install(_ file: ContentFile) async {
        // ⚠️ 전역(launcher.progress)에도 같이 올린다. 예전에는 이 화면의 @State 에만
        //    담았는데, 설치 중에 목록으로 돌아가거나 화면을 닫으면 **진척도가 통째로
        //    사라졌다.** 모드 로더 설치는 몇 분씩 걸려서 그동안 멈춘 것과 구분이 안 된다.
        let job = isPack ? PackInstall(itemId: item.id, name: item.name) : nil
        launcher.packInstall = job
        defer { if job != nil { launcher.packInstall = nil } }
        let installer = ContentInstaller(onProgress: { p in
            Task { @MainActor in
                progress = p
                launcher.progress = p
                job?.update(p)
            }
        }, tuning: { await job?.tuning })
        do {
            if isPack {
                let meta = try await installer.installModpack(
                    item, file: file, versions: launcher.versions
                )
                result = String(localized: "\(meta.name) 설치 완료 — 설치됨 탭에서 실행하세요.")
            } else if let target {
                try await installer.installFile(file, type: item.type, source: item.source, into: target)
                var message = String(localized: "\(target.name) 에 \(file.fileName) 을(를) 넣었습니다.")
                if item.type == .shader,
                   let note = ContentInstaller.shaderPrerequisiteNote(for: target) {
                    message += "\n\n" + note
                }
                result = message
            } else {
                result = String(localized: "먼저 인스턴스를 하나 만들어 주세요.")
            }
        } catch {
            progress = DownloadProgress(phase: .error, error: error.localizedDescription)
            launcher.progress = progress
            result = error.localizedDescription
        }
    }

    /// HTML/마크다운에서 태그와 링크 문법만 걷어낸다.
    static func plainText(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "!?\\[([^\\]]*)\\]\\([^)]*\\)", with: "$1",
                                  options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
