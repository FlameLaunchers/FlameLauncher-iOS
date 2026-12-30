import SwiftUI

/// 왼쪽 메뉴. 마인크래프트 런처의 좌측 사이드바에 해당한다.
///
/// ⚠️ 두 종류가 섞여 있다:
///   - `instances` / `notes` 는 **오른쪽 칸을 바꾼다**(선택 상태로 표시)
///   - `modpacks` / `settings` 는 **기존 전체 화면을 민다**(오른쪽 꺾쇠로 표시)
///
///   후자를 인라인으로 넣지 않는 이유: 그 화면들의 동작 버튼(설정의 저장·초기화)이
///   네비게이션 바 툴바에 있는데, 메인 화면은 네비바를 숨긴다. 그대로 끼우면
///   버튼이 통째로 사라진다.
enum MainSection: String, CaseIterable, Identifiable {
    case instances, modpacks, settings, keyboard, notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .instances: return String(localized: "인스턴스 선택")
        case .modpacks:  return String(localized: "모드팩 설치")
        case .settings:  return String(localized: "옵션 · 렌더러")
        case .keyboard:  return String(localized: "키보드 편집")
        case .notes:     return String(localized: "업데이트 노트")
        }
    }

    var subtitle: String {
        switch self {
        case .instances: return String(localized: "버전을 고르고 실행")
        case .modpacks:  return "CurseForge · Modrinth"
        case .settings:  return String(localized: "메모리 · 해상도 · 렌더러")
        case .keyboard:  return String(localized: "화면 버튼 배치")
        case .notes:     return String(localized: "릴리스 목록")
        }
    }

    var icon: PixelIcon {
        switch self {
        case .instances: return .block
        case .modpacks:  return .chest
        case .settings:  return .sliders
        case .keyboard:  return .keyboard
        case .notes:     return .book
        }
    }

    /// true 면 오른쪽 칸을 바꾸고, false 면 전체 화면을 민다.
    var showsInDetail: Bool { self == .instances || self == .notes }

    var route: Route? {
        switch self {
        case .modpacks: return .contentBrowser
        case .settings: return .settings
        case .keyboard: return .keyLayout
        default:        return nil
        }
    }
}

enum MainTab: String, CaseIterable, Identifiable {
    case installed, release, all

    var id: String { rawValue }
    var label: String {
        switch self {
        case .installed: return String(localized: "설치됨")
        case .release:   return String(localized: "정식")
        case .all:       return String(localized: "전체")
        }
    }

    var icon: PixelIcon {
        switch self {
        case .installed: return .disk
        case .release:   return .star
        case .all:       return .grid
        }
    }
}

/// 안드로이드 `MainScreen` 이식.
///
/// 레이아웃 규칙도 그대로 옮겼다:
///  - iPad: 좌 목록(0.62) + 우 실행 패널(0.38)
///  - iPhone: 상단 52pt 앱바 + 목록 + 하단 실행 바 (목록에 세로 공간을 최대한 내준다)
struct MainView: View {
    @Environment(LauncherModel.self) private var launcher
    @Environment(AuthStore.self) private var auth

    @State private var tab: MainTab = .installed
    @State private var section: MainSection = .instances
    @State private var showLoaderSheet = false
    @State private var instances = InstanceStore.shared.instances

    private var tablet: Bool { Sizing.isTablet }

    var body: some View {
        @Bindable var launcher = launcher

        ZStack {
            PixelBackground()

            VStack(spacing: 0) {
                if tablet { ProfileHeader() } else { MobileTopBar() }
                splitBody
            }
            // ⚠️ 예전에는 ZStack 위에 겹쳐 올리고, 목록 끝에 `Color.clear.frame(height: 80)`
            //    같은 상수로 자리를 비워 뒀다. 그 상수가 바 높이와 어긋나면 목록 마지막 줄이
            //    바에 가려 끝까지 안 내려간다(실제로 그랬다).
            //    safeAreaInset 으로 주면 SwiftUI 가 스크롤 인셋을 알아서 맞춘다 — 상수가 필요 없다.
            //    ⚠️ 설치됨 탭에서는 띄우지 않는다. 목록 아래 InstalledPanel 이 이미 같은 것을
            //       — 인스턴스 이름, MC 버전, ▶실행 — 전부 들고 있어서 두 번 나온다.
            //       거긴 렌더러 선택까지 있으니 그쪽을 남긴다.
            // 설치 진행 표시. 어떤 탭이든, 폰이든 태블릿이든 항상 보여야 한다 —
            // 모드 로더·모드팩 설치는 몇 분씩 걸리고, 그동안 아무 표시가 없으면
            // 멈춘 것과 구분이 안 된다.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if launcher.progress.isActive || launcher.progress.phase == .error {
                    ProgressRow(progress: launcher.progress)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(PixelBar(edge: .top).ignoresSafeArea())
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !tablet && tab != .installed { MobileBottomBar(tab: tab, onPlay: play) }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showLoaderSheet) {
                // ⚠️ 시트/커버는 SwiftUI 가 **별도의 PresentationHostingController** 로 띄운다.
                //    우리는 환경을 루트 UIHostingController 바깥에서 걸기 때문에(AppDelegate),
                //    iOS 는 알아서 복사해 주지만 맥('Designed for iPad')은 안 해준다 —
                //    그쪽에서 @Environment(LauncherModel.self) 를 읽는 순간
                //    "No Observable object of type LauncherModel found" 로 죽는다.
                //    모달 경계에서는 직접 넣어준다.
            Group {
                if let version = launcher.selectedVersion {
                    LoaderSelectSheet(version: version) { loader, loaderVersion in
                        showLoaderSheet = false
                        Task { await launcher.installAndPlay(version: version, loader: loader,
                                                             loaderVersion: loaderVersion) }
                    }
                }
            }
            .environment(launcher)
            .environment(auth)
        }
        .overlay {
            if let meta = launcher.launchingInstance { LaunchingDialog(meta: meta) }
        }
        // 세션 갱신 실패를 알린다(로그인 중의 오류는 로그인 화면이 직접 보여준다).
        // 알림 채널은 `launcher.alert` 하나다(RootView 가 그린다).
        .onChange(of: auth.error) { _, message in
            guard let message, !message.isEmpty else { return }
            launcher.alert = LauncherModel.AlertMessage(title: String(localized: "로그인 실패"), message: message)
            auth.error = nil
        }
        .fullScreenCover(isPresented: Bindable(auth).isLoginPresented) {
            LoginView().environment(auth)   // 모달 경계에서는 직접 넣는다(위의 시트 주석 참고)
        }
        .onAppear {
            InstanceStore.shared.reload()
            instances = InstanceStore.shared.instances
            tab = instances.isEmpty ? .release : .installed
            if launcher.selectedInstanceId == nil { launcher.selectedInstanceId = instances.first?.id }
        }
        .onChange(of: launcher.runningInstance) { _, running in
            // 게임에서 돌아오면 목록을 다시 읽는다(세이브/모드가 늘었을 수 있다).
            if running == nil {
                InstanceStore.shared.reload()
                instances = InstanceStore.shared.instances
            }
        }
    }

    // MARK: - 탭

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(MainTab.allCases) { item in
                let count = count(for: item)
                Button { tab = item } label: {
                    HStack(spacing: 7) {
                        item.icon.view(14)
                        Text(item.label).font(.flame(size: 12, weight: .bold))
                        if count > 0 {
                            Text("\(count)").font(.flame(size: 10)).foregroundStyle(FlameColor.light)
                        }
                    }
                    .foregroundStyle(.white)
                    .pixelShadow()
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: Sizing.isTablet ? 44 : 38)
                    .pixelBox(.stone(selected: tab == item))
                    .flameTappable()
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    private func count(for item: MainTab) -> Int {
        switch item {
        case .installed: return instances.count
        case .release:   return launcher.versions.count { $0.isRelease }
        case .all:       return launcher.versions.count
        }
    }

    // MARK: - 본문 (1 : 5 분할)

    /// 마인크래프트 런처와 같은 배치 — 왼쪽 좁은 칸에서 버전을 고르고,
    /// 오른쪽 넓은 칸에 업데이트 노트를 띄운다.
    ///
    /// ⚠️ 앱 전체가 가로 고정이라(orientationMask = .landscape) 1:5 가 성립한다.
    ///    세로였다면 왼쪽이 종잇장이 된다.
    private var splitBody: some View {
        GeometryReader { geo in
            HStack(spacing: 0) {
                sidebar
                    // 2 : 4 — 메뉴 이름이 잘리지 않을 만큼은 줘야 한다.
                    //         1/6 일 때는 "정식 출…" 처럼 전부 잘렸다.
                    .frame(width: max(geo.size.width / 3, 210))

                Rectangle().fill(.black).frame(width: 2)

                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    // MARK: - 왼쪽 메뉴

    private var sidebar: some View {
        ScrollView {
            VStack(spacing: Sizing.isTablet ? 6 : 5) {
                ForEach(MainSection.allCases) { item in
                    SectionRow(section: item, selected: section == item) {
                        if let route = item.route {
                            launcher.path.append(route)
                        } else {
                            section = item
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .scrollContentBackground(.hidden)
        .background(Color.black.opacity(0.38).ignoresSafeArea())
    }

    // MARK: - 오른쪽 본문

    @ViewBuilder
    private var detail: some View {
        switch section {
        case .notes:
            ReleaseNotesView()
        default:
            VStack(spacing: 0) {
                tabBar
                content
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if launcher.isLoadingVersions && tab != .installed {
            Spacer()
            PixelSpinner()
            Spacer()
        } else if launcher.versions.isEmpty, tab != .installed {
            // ⚠️ 예전에는 그냥 빈 목록이었다. 앱 시작 때 한 번 실패하면 이유도 없이
            //    아무것도 안 뜨고, 모드팩 설치까지 조용히 막혔다(베이스 버전을 여기서 찾는다).
            Spacer()
            VStack(spacing: 10) {
                PixelIcon.signal.view(36)
                Text("버전 목록을 가져오지 못했어요")
                    .font(.flame(size: 14, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                if let reason = launcher.versionLoadError {
                    Text(reason)
                        .font(.flame(size: 11)).foregroundStyle(FlameColor.textSub)
                        .multilineTextAlignment(.center)
                }
                Button("다시 시도") { Task { await launcher.loadVersions() } }
                    .buttonStyle(PixelButtonStyle(role: .stone, height: 40, expand: false))
            }
            .padding(32)
            Spacer()
        } else {
            // ⚠️ 예전에는 태블릿에서 오른쪽에 실행 패널(sidePanel)을 뒀다. 이제 그 자리는
            //    업데이트 노트가 쓰므로, 실행은 목록 아래 고정 바에서 한다.
            // ⚠️ 정식·전체 탭에는 아래 띠를 두지 않는다. 거기서 고를 게 없기 때문이다 —
            //    행을 누르면 바로 설치로 넘어간다. 실행 대상은 설치됨 탭이 갖는다.
            VStack(spacing: 0) {
                list
                if tab == .installed { sidePanel }
            }
        }
    }

    @ViewBuilder
    private var list: some View {
        @Bindable var launcher = launcher

        if tab == .installed {
            InstancesList(
                instances: instances,
                selectedId: $launcher.selectedInstanceId,
                onOpenSettings: { launcher.path.append(.instanceSettings($0.id)) }
            )
        } else {
            VersionsList(
                versions: tab == .release ? launcher.versions.filter(\.isRelease) : launcher.versions,
                onPick: install
            )
        }
    }

    /// ⚠️ 호출부가 이미 `tab == .installed` 안에 있다. 여기서 또 분기하면 죽은 가지가 생긴다
    ///    (실제로 정식·전체용 패널이 하나 더 있었는데 영원히 그려지지 않았다).
    private var sidePanel: some View {
        InstalledPanel(count: instances.count, selected: selectedInstance, onLaunch: play)
    }

    private var selectedInstance: InstanceMeta? {
        instances.first { $0.id == launcher.selectedInstanceId }
    }

    // MARK: - 실행

    /// 설치됨 탭의 실행 버튼.
    private func play() {
        guard auth.isLoggedIn else {
            auth.presentLogin()
            return
        }
        if let meta = selectedInstance { launcher.launch(meta) }
    }

    /// 정식·전체 탭에서 버전을 눌렀을 때 — 로더를 고르고 새 인스턴스를 만든다.
    /// 설치됨 탭의 "선택됨" 카드를 눌렀을 때도 같은 곳으로 온다(버전 바꿔 다시 설치).
    private func install(_ version: VersionEntry) {
        guard auth.isLoggedIn else {
            auth.presentLogin()
            return
        }
        launcher.selectedVersion = version
        showLoaderSheet = true
    }
}

// MARK: - 상단바 (iPhone)

/// 안드로이드가 태블릿 배너를 축소해 쓰던 걸 버리고 폰 전용으로 새로 만든 52pt 앱바.
/// 리스트에 세로 공간을 최대한 내주는 게 목표다.
private struct MobileTopBar: View {
    @Environment(LauncherModel.self) private var launcher
    @Environment(AuthStore.self) private var auth

    var body: some View {
        @Bindable var launcher = launcher

        HStack(spacing: 0) {
            // ⚠️ 원본 PNG 는 711×711 중 실제 그림이 190×311 뿐이고 나머지는 투명이었다.
            //    그래서 20pt 로 그려도 불꽃이 7pt 남짓밖에 안 됐다 — 자산 자체를 잘라 두고
            //    표시 크기도 키운다.
            PixelatedImage(name: "logo", size: 30)
            Spacer().frame(width: 8)
            Text("FlameLauncher")
                .font(.flame(size: 16, weight: .bold))
                .foregroundStyle(FlameColor.textMain)
                .pixelShadow()
                .lineLimit(1)
            Spacer()

            // ⚠️ 콘텐츠·설정·키보드는 전부 왼쪽 메뉴로 옮겼다 — 상단에 남겨 두면
            //    같은 곳으로 가는 입구가 두 개가 된다.

            ProfileAvatar(size: 32)
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .background(PixelBar(edge: .bottom).ignoresSafeArea())
    }

}

// MARK: - 상단 배너 (iPad)

private struct ProfileHeader: View {
    @Environment(LauncherModel.self) private var launcher
    @Environment(AuthStore.self) private var auth

    var body: some View {
        @Bindable var launcher = launcher

        HStack(spacing: 16) {
            ProfileAvatar(size: 52)

            VStack(alignment: .leading, spacing: 3) {
                Text(auth.isLoggedIn ? (auth.username ?? "") : "로그인이 필요합니다")
                    .font(.flame(size: 18, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                Text(auth.isLoggedIn ? "Microsoft 계정으로 로그인됨" : "탭해서 Microsoft 계정으로 로그인")
                    .font(.flame(size: 12))
                    .foregroundStyle(FlameColor.textSub)
            }

            Spacer()

            // ⚠️ 콘텐츠·설정·키보드는 전부 왼쪽 메뉴로 옮겼다 — 상단에 남겨 두면
            //    같은 곳으로 가는 입구가 두 개가 된다.
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(PixelBar(edge: .bottom).ignoresSafeArea())
    }

}

/// 스킨 얼굴 아바타 + 로그인 메뉴. 안드로이드 `loadSkinFace` + DropdownMenu 대응.
private struct ProfileAvatar: View {
    @Environment(AuthStore.self) private var auth
    @Environment(LauncherModel.self) private var launcher
    let size: CGFloat

    var body: some View {
        Button(action: tap) {
            Group {
                if let url = auth.session?.faceURL {
                    AsyncImage(url: url) { image in
                        image.resizable().interpolation(.none)   // 스킨은 픽셀 아트 — 보간 끄기
                    } placeholder: {
                        PixelIcon.person.view(size * 0.6)
                    }
                } else {
                    PixelIcon.person.view(size * 0.6)
                }
            }
            .frame(width: size - 4 * PixelBox.unit, height: size - 4 * PixelBox.unit)
            .padding(2 * PixelBox.unit)
            .pixelBox(.stone(selected: auth.isLoggedIn))
            .frame(minWidth: 44, minHeight: 44)
            .flameTappable()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(auth.isLoggedIn ? (auth.username ?? "") : String(localized: "로그인")))
    }

    private func tap() {
        guard auth.isLoggedIn else { return auth.presentLogin() }
        launcher.alert = LauncherModel.AlertMessage(
            title: auth.username ?? "", message: String(localized: "Microsoft 계정으로 로그인됨"),
            confirmTitle: String(localized: "로그아웃"), cancelTitle: String(localized: "닫기"),
            confirm: { auth.logout() }, cancellable: true)
    }
}

// MARK: - 목록

/// ⚠️ 여기서는 버전을 **고르는 게 아니라 설치한다.** 예전에는 행을 누르면 선택 상태만
///    바뀌고, 아래 띠에서 다시 Play 를 눌러야 했다 — 한 동작을 두 곳에 나눠 둔 셈이었다.
///    누르면 바로 로더 선택으로 넘어간다. 그래서 선택 표시도, 아래 띠도 없다.
private struct VersionsList: View {
    let versions: [VersionEntry]
    let onPick: (VersionEntry) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 6) {
                ForEach(versions) { version in
                    VersionRow(version: version)
                        .onTapGesture { onPick(version) }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .scrollContentBackground(.hidden)
    }
}

private struct VersionRow: View {
    let version: VersionEntry

    var body: some View {
        HStack(spacing: 10) {
            Text(version.id)
                .font(.flame(size: Sizing.pick(14, 12, 10), weight: .bold))
                .foregroundStyle(FlameColor.textMain)
                .lineLimit(1)

            PixelTag(text: Text(version.type), color: tagColor)

            if !VersionRules.isSupported(version.id) {
                Text("미지원")
                    .font(.flame(size: Sizing.pick(10, 9, 8)))
                    .foregroundStyle(FlameColor.red)
            }

            Spacer()

            PixelIcon.download.view(12).opacity(0.8)   // 누르면 설치로 간다
        }
        .padding(.horizontal, Sizing.pick(14, 12, 10))
        .padding(.vertical, Sizing.pick(13, 11, 9))
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.row(selected: false))
        .contentShape(Rectangle())
    }

    private var tagColor: Color {
        if version.isRelease { return FlameColor.tagRelease }
        if version.isSnapshot { return FlameColor.tagSnapshot }
        return FlameColor.tagOld
    }
}

private struct InstancesList: View {
    let instances: [InstanceMeta]
    @Binding var selectedId: String?
    let onOpenSettings: (InstanceMeta) -> Void

    var body: some View {
        if instances.isEmpty {
            VStack(spacing: 6) {
                PixelIcon.chest.view(48)
                Text("설치된 인스턴스가 없어요")
                    .font(.flame(size: 13)).foregroundStyle(FlameColor.textSub)
                Text("버전 탭에서 원하는 버전을 골라 내려받으세요")
                    .font(.flame(size: 11))
                    .foregroundStyle(FlameColor.textSub.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(32)
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(instances) { meta in
                        InstanceRow(meta: meta, selected: meta.id == selectedId,
                                    onOpenSettings: { onOpenSettings(meta) })
                            .onTapGesture { selectedId = meta.id }
                    }
                }
                .padding(.horizontal, 16)
                // ⚠️ 위쪽 여백은 두지 않는다 — 탭바 바로 아래라 이중으로 떠 보인다.
                .padding(.bottom, 8)
            }
            .scrollContentBackground(.hidden)
        }
    }
}

private struct InstanceRow: View {
    let meta: InstanceMeta
    let selected: Bool
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: Sizing.isCompact ? 8 : 12) {
            InstanceIcon(meta: meta, size: Sizing.pick(32, 26, 22))

            VStack(alignment: .leading, spacing: 2) {
                Text(meta.name)
                    .font(.flame(size: Sizing.pick(14, 12, 10), weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                    .lineLimit(1)
                // 좁은 화면에서는 "MC {버전} · {로더}" 가 한 줄에 안 들어가 잘린다 — 로더만.
                Text(Sizing.isCompact ? meta.loaderLabel : "MC \(meta.mcVersion) · \(meta.loaderLabel)")
                    .font(.flame(size: Sizing.pick(11, 9, 8)))
                    .foregroundStyle(FlameColor.textSub)
                    .lineLimit(1)
            }

            Spacer()

            if selected { PixelIcon.check.view(16) }

            PixelIconButton(icon: .gear, label: "인스턴스 설정", side: Sizing.pick(36, 32, 30),
                            action: onOpenSettings)
        }
        .padding(.horizontal, Sizing.pick(14, 10, 8))
        .padding(.vertical, Sizing.pick(10, 7, 6))
        .pixelBox(.row(selected: selected))
        .contentShape(Rectangle())
    }
}

/// 인스턴스 아이콘. 다운로드한 콘텐츠 로고가 있으면 그것, 없으면 로더 아이콘.
struct InstanceIcon: View {
    let meta: InstanceMeta
    let size: CGFloat

    var body: some View {
        Group {
            if let url = meta.iconURL, FileManager.default.fileExists(atPath: url.path),
               let data = try? Data(contentsOf: url), let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                // 정사각 캔버스에 담아 둔 그림이라 비율을 지켜 넣는다.
                Image(meta.fallbackAsset).resizable().scaledToFit()
            }
        }
        .frame(width: size, height: size)
        .clipped()
    }
}

// MARK: - 실행 패널

/// 설치됨 탭의 실행 줄. 폰에서도 이게 유일하다 — 예전엔 아래에 MobileBottomBar 가
/// 같은 내용(이름 · MC 버전 · ▶실행)을 한 번 더 그려서 둘이 겹쳐 있었다.
private struct InstalledPanel: View {
    @Environment(AuthStore.self) private var auth
    let count: Int
    let selected: InstanceMeta?
    let onLaunch: () -> Void

    /// 한 줄에 놓이는 카드 셋(버전 · 실행)의 공통 높이.
    private static var rowHeight: CGFloat { Sizing.isTablet ? 48 : 44 }

    var body: some View {
        if let selected {
            HStack(alignment: .center, spacing: 12) {
                // ⚠️ 표시 전용이다. 예전에는 눌러서 버전 목록이 열렸는데, 고른 버전으로
                //    **새 인스턴스를 만드는** 동작이라 "선택된 인스턴스를 바꾼다" 로 읽혀
                //    오해를 샀다. 새 인스턴스는 왼쪽 목록/브라우저에서 만든다.
                //    렌더러도 여기 있었지만 인스턴스 설정으로 되돌렸다 — 이 줄은
                //    "무엇을 · 실행" 두 가지만 말한다.
                VStack(alignment: .leading, spacing: 2) {
                    Text(selected.name)
                        .font(.flame(size: 14, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                        .lineLimit(1)
                    Text("MC \(selected.mcVersion) · \(selected.loaderLabel)")
                        .font(.flame(size: 11)).foregroundStyle(FlameColor.textSub)
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                // 실행 버튼과 같은 높이. 안쪽 여백으로 높이를 정하면 줄 수가 다른
                // 카드끼리 몇 pt 씩 어긋난다.
                .frame(maxWidth: .infinity, minHeight: Self.rowHeight,
                       maxHeight: Self.rowHeight, alignment: .leading)
                .pixelBox(.slot)

                Button(action: onLaunch) { PlayLabel(loggedIn: auth.isLoggedIn) }
                    .buttonStyle(PixelButtonStyle(height: Self.rowHeight))
                    .frame(width: Sizing.isTablet ? 140 : 112)
            }
            .padding(.horizontal, Sizing.isTablet ? 16 : 10)
            .padding(.vertical, Sizing.isTablet ? 12 : 8)
        } else {
            Text("왼쪽 목록에서 인스턴스를 선택하세요")
                .font(.flame(size: 12)).foregroundStyle(FlameColor.textSub)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 18)
        }
    }

}

/// 진행 상태 한 줄 — 문구 + 얇은 막대.
///
/// 총 개수를 모르는 단계(매니페스트 · 클라이언트)에서는 퍼센트가 의미 없으므로
/// 막대를 부정형(indeterminate)으로 두지 않고 아예 감춘다. 0%에 멈춘 막대는
/// "멈췄다"로 읽힌다.
/// ⚠️ private 이 아니다 — ContentDetailView 도 쓴다.
struct ProgressRow: View {
    let progress: DownloadProgress
    /// 여러 단계를 합친 전체 진행률. 없으면 지금 단계의 진행률을 쓴다.
    var fraction: Double?

    private var shown: Double? { fraction ?? (progress.total > 0 ? progress.fraction : nil) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(progress.label)
                    .font(.flame(size: 10))
                    .foregroundStyle(progress.phase == .error ? FlameColor.red : FlameColor.textSub)
                    .lineLimit(1)
                Spacer()
                if let shown {
                    Text("\(Int(shown * 100))%")
                        .font(.flame(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(FlameColor.textSub)
                }
            }

            if let shown { PixelProgressBar(fraction: shown) }
        }
    }
}

// MARK: - 하단바 (iPhone)

/// 안드로이드에서 버전용 BottomPanel / 인스턴스용 InstanceLaunchBar 로 나뉘어 있던 걸
/// 하나로 합쳤다. 56pt 고정, 왼쪽엔 선택 항목 한 줄, 오른쪽엔 Play 하나.
private struct MobileBottomBar: View {
    @Environment(LauncherModel.self) private var launcher
    @Environment(AuthStore.self) private var auth
    let tab: MainTab
    let onPlay: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            // ⚠️ 진행 표시는 여기 있으면 안 된다. 이 바는 설치됨 탭·태블릿에서 그리지
            //    않는데, 모드 로더 설치는 바로 그 탭에서 시작한다 — 진척도가 통째로
            //    사라졌다. 탭·기기와 무관하게 뜨도록 본문 쪽으로 옮겼다.
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.flame(size: 12, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.flame(size: 9))
                        .foregroundStyle(FlameColor.textSub)
                        .lineLimit(1)
                }
                Spacer()
                Button(action: onPlay) {
                    if launcher.progress.isActive {
                        PixelSpinner(size: 18)
                    } else {
                        PlayLabel(loggedIn: auth.isLoggedIn)
                    }
                }
                .buttonStyle(PixelButtonStyle(height: 40))
                .frame(width: 112)
                .disabled(!canPlay)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(PixelBar(edge: .top).ignoresSafeArea())
    }

    private var selectedInstance: InstanceMeta? {
        InstanceStore.shared.instances.first { $0.id == launcher.selectedInstanceId }
    }

    private var title: String {
        tab == .installed
            ? (selectedInstance?.name ?? String(localized: "인스턴스를 선택하세요"))
            : (launcher.selectedVersion?.id ?? String(localized: "버전을 선택하세요"))
    }

    private var subtitle: String {
        tab == .installed
            ? (selectedInstance.map { "MC \($0.mcVersion) · \($0.loaderLabel)" } ?? "")
            : (launcher.selectedVersion?.type ?? "")
    }

    private var canPlay: Bool {
        if launcher.progress.isActive { return false }
        if !auth.isLoggedIn { return true }   // 누르면 로그인으로 유도
        return tab == .installed
            ? selectedInstance != nil
            : launcher.selectedVersion.map { VersionRules.isSupported($0.id) } ?? false
    }
}

/// 실행 버튼의 글자. 두 곳(설치됨 줄 · 하단바)이 같은 것을 쓴다.
private struct PlayLabel: View {
    let loggedIn: Bool

    var body: some View {
        if loggedIn {
            PixelLabel("실행", icon: .play, size: 12)
        } else {
            Text("로그인")
        }
    }
}

// MARK: - 실행 준비 모달

private struct LaunchingDialog: View {
    let meta: InstanceMeta

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    PixelSpinner()
                    Text("게임을 실행하는 중")
                        .font(.flame(size: Sizing.isTablet ? 16 : 14, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                }
                Text(meta.name)
                    .font(.flame(size: Sizing.isTablet ? 14 : 12, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                    .lineLimit(2)
                Text("마인크래프트를 준비하고 있어요.\n잠시만 기다려 주세요.")
                    .font(.flame(size: Sizing.isTablet ? 12 : 10))
                    .foregroundStyle(FlameColor.textSub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
            // ⚠️ maxWidth 로 두면 **내용이 폭을 정한다.** 서브 문구가 한 줄로 뻗어서
            //    바닐라(이름이 짧다)든 모드팩이든 늘 360 까지 벌어졌다.
            //    고정 폭이라야 어느 인스턴스에서나 같은 크기로 보인다.
            .frame(width: Sizing.isTablet ? 300 : 240, alignment: .leading)
            .pixelBox(.panel)
        }
    }
}

// MARK: - 왼쪽 메뉴 행

/// ⚠️ 두 종류를 한 눈에 구분해야 한다 — 오른쪽 칸을 바꾸는 항목은 **선택 상태**로,
///    전체 화면을 미는 항목은 **꺾쇠**로 표시한다. 같은 모양이면 눌러봐야 알 수 있다.
private struct SectionRow: View {
    let section: MainSection
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                section.icon.view(20)

                VStack(alignment: .leading, spacing: 1) {
                    Text(section.title)
                        .font(.flame(size: 13, weight: .bold))
                        .foregroundStyle(selected ? FlameColor.light : .white)
                    Text(section.subtitle)
                        .font(.flame(size: 10))
                        .foregroundStyle(.white.opacity(0.85))
                }
                .lineLimit(1)
                .pixelShadow()

                Spacer(minLength: 4)

                if !section.showsInDetail { PixelIcon.forward.view(10) }
            }
            .padding(.horizontal, 12)
            // ⚠️ 폰 가로에서 항목 6개가 **스크롤 없이** 들어가야 한다. 11pt 였을 때는
            //    한 줄이 51pt 라 6줄이 346pt — 상단바를 뺀 가용 높이(약 320pt)를 넘겨
            //    마지막 두 개("온라인 LAN"·"업데이트 노트")가 화면 밖으로 밀렸다.
            //    스크롤은 되지만, 메뉴가 스크롤될 거라고 기대하는 사람은 없다.
            .padding(.vertical, Sizing.isTablet ? 11 : 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(.stone(selected: selected))
        }
        .buttonStyle(.plain)
    }
}

