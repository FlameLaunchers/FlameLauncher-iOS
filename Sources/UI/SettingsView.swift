import SwiftUI
import UniformTypeIdentifiers

/// JVM/게임플레이 설정 화면. 안드로이드 `SettingsScreen` 이식.
/// 섹션 구성(렌더러 → 화면 → 메모리 → 게임플레이 → 고급)과 문구를 그대로 유지했다.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var settings = JvmSettingsStore.load()
    @State private var renderer = RendererStore.load()
    @State private var saved = false
    @State private var language = AppLanguage.current
    @State private var pairingReady = PairingFile.isReady
    @State private var showPairingPicker = false
    @State private var pairingError = false
    @State private var pairingUnreadable = false
    @State private var pairingResult: PairingFile.ImportResult?

    private let ceiling = JvmSettingsStore.maxHeapCeilingMb

    var body: some View {
        PixelScreen(String(localized: "JVM 설정")) {
            ScrollView {
                VStack(spacing: Sizing.isTablet ? 16 : 10) {
                    languageSection
                    rendererSection
                    screenSection
                    memorySection
                    gameplaySection
                    pairingSection
                    advancedSection
                }
                .padding(Sizing.isTablet ? 20 : 12)
            }
        } trailing: {
            // 저장했다는 표시는 버튼 자리에서 한다 — 목록 맨 위에 띄우면 아래로 내린 화면에서는 안 보인다.
            if saved {
                PixelLabel("설정을 저장했어요", icon: .check)
                    .font(.flame(size: 12)).foregroundStyle(FlameColor.green)
            } else {
                Button("초기화") {
                    settings = JvmSettingsStore.reset()
                    flashSaved()
                }
                .buttonStyle(PixelButtonStyle(role: .stone, height: 36, expand: false))
                Button("저장") {
                    JvmSettingsStore.save(settings)
                    RendererStore.save(renderer)
                    flashSaved()
                }
                .buttonStyle(PixelButtonStyle(height: 36, expand: false))
            }
        }
        .pixelDialog(Text("파일을 읽지 못했습니다"), isPresented: $pairingUnreadable,
                     message: Text("파일 앱에서 '나의 iPhone → FlameLauncher' 폴더에 페어링 파일을 넣고 앱을 다시 열면 자동으로 가져옵니다."),
                     buttons: [PixelDialogButton(title: "확인")])
        .pixelDialog(Text("이 파일은 페어링 파일이 아닙니다"), isPresented: $pairingError,
                     message: Text("idevice-tools 의 rppairing 으로 만든 파일이어야 합니다(public_key 가 들어 있는 500바이트 안팎)."),
                     buttons: [PixelDialogButton(title: "확인")])
    }

    // MARK: - 섹션

    private var languageSection: some View {
        Section(String(localized: "언어"),
                note: String(localized: "고르면 다음에 앱을 열 때부터 그 언어로 나옵니다.")) {
            ForEach(AppLanguage.allCases) { item in
                Button {
                    language = item
                    AppLanguage.apply(item)
                } label: {
                    HStack {
                        Text(item.displayName)
                            .font(.flame(size: Sizing.isTablet ? 14 : 12, weight: .bold))
                            .foregroundStyle(FlameColor.textMain)
                        Spacer()
                        if language == item {
                            PixelIcon.check.view(14)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pixelBox(.row(selected: language == item))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var rendererSection: some View {
        Section("기본 렌더러", note: "새 인스턴스가 사용할 렌더러. 인스턴스별로 따로 지정할 수도 있어요.") {
            ForEach(Renderer.allCases) { item in
                Button { renderer = item } label: {
                    HStack(alignment: .top, spacing: 12) {
                        item.icon.view(24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.displayName)
                                .font(.flame(size: Sizing.isTablet ? 14 : 12, weight: .bold))
                                .foregroundStyle(FlameColor.textMain)
                            Text(item.summary)
                                .font(.flame(size: Sizing.isTablet ? 12 : 10))
                                .foregroundStyle(FlameColor.textSub)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        if renderer == item {
                            PixelIcon.check.view(14)
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .pixelBox(.row(selected: renderer == item))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 지금 배율에서 HUD 가 얼마나 커지는지. 기준은 55%(가장 흔한 기본값)가 아니라
    /// **이 화면에서 가능한 최대**(가상 높이 240)로 잡는다 — "최대의 몇 %" 가 직관적이다.
    private var hudLabel: String {
        let full = JvmSettings.lastFullFramebufferHeight
        let now = JvmSettings.hudRelativeSize(fullHeightPx: full,
                                              percent: settings.resolutionScalePercent)
        let best = (JvmSettings.resScaleMin...JvmSettings.resScaleMax)
            .map { JvmSettings.hudRelativeSize(fullHeightPx: full, percent: $0) }
            .max() ?? now
        return "\(Int((now / best * 100).rounded()))%"
    }

    private var screenSection: some View {
        Section("화면 설정") {
            toggleRow(.monitor, String(localized: "전체 화면"), String(localized: "시스템 바를 숨기고 화면을 꽉 채웁니다"),
                      isOn: $settings.fullscreen)

            sliderRow(
                .resize, String(localized: "렌더 해상도"),
                value: Binding(
                    get: { Double(settings.resolutionScalePercent) },
                    set: { settings.resolutionScalePercent = Int($0) }
                ),
                range: Double(JvmSettings.resScaleMin)...Double(JvmSettings.resScaleMax),
                step: 5,
                valueLabel: "\(settings.resolutionScalePercent)% · HUD \(hudLabel)",
                note: String(localized: "낮출수록 프레임버퍼가 작아져 FPS가 오르고 화면은 약간 흐려집니다.\n")
                    + String(localized: "HUD 크기는 배율에 비례하지 않습니다 — 마인크래프트가 가상 화면을 ")
                    + String(localized: "최소 320x240 으로 잡아서, 배율을 올렸는데 인벤토리가 작아지는 구간이 ")
                    + String(localized: "있습니다. 위 HUD 배수가 클수록 인벤토리·핫바가 큽니다.")
            )

            hudRow
        }
    }

    /// HUD 크기를 해상도와 **따로** 고르게 한다.
    ///
    /// ⚠️ "자동" 은 마인크래프트가 정하는 값이고, 폰 가로 화면에서는 항상 스케일 2 에서
    ///    막힌다(가상 화면 ≥ 320x240 이 하드코딩돼 있다). 그 위 단계들은 그 하한을
    ///    실행 중에 낮춰서 얻는 것이라 게임 설정만으로는 나오지 않는다.
    ///
    /// ⚠️ **잘리는 단계는 아예 못 고르게 한다.** 하한을 낮추면 GUI 가 화면보다 커질 수
    ///    있는데(대형 상자가 222 로 가장 크다), 그건 HUD 가 커진 게 아니라 못 쓰게 된
    ///    것이다. 지금 해상도에서 안 되는 단계에는 필요한 해상도를 같이 적어 준다.
    private var hudRow: some View {
        let fullH = JvmSettings.lastFullFramebufferHeight
        let fbH = fullH * settings.resolutionScalePercent / 100
        let maxScale = JvmSettings.maxHudScale(framebufferHeight: fbH)
        let autoScale = JvmSettings.guiScale(fullHeightPx: fullH,
                                             percent: settings.resolutionScalePercent)
        let chosen = settings.hudScale == 0
            ? autoScale
            : JvmSettings.effectiveHudScale(settings.hudScale, framebufferHeight: fbH)

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                PixelIcon.search.view(18)
                Text("HUD 크기").font(.flame(size: 14, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                Spacer()
                Text(settings.hudScale == 0 ? "자동 (\(autoScale)배)" : "\(chosen)배")
                    .font(.flame(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(FlameColor.primary)
            }

            HStack(spacing: 6) {
                hudChoice(0, label: String(localized: "자동"), enabled: true)
                ForEach(2...4, id: \.self) { value in
                    hudChoice(value, label: "\(value)배", enabled: value <= maxScale)
                }
            }

            Text(hudNote(maxScale: maxScale, autoScale: autoScale, fullH: fullH))
                .font(.flame(size: 10))
                .foregroundStyle(FlameColor.textSub)
        }
        .padding(14)
        .pixelBox(.slot)
    }

    /// 고를 수 없는 단계는 눌리지 않고 흐리게 둔다 — 숨기면 왜 없는지 알 수 없다.
    private func hudChoice(_ value: Int, label: String, enabled: Bool) -> some View {
        let selected = settings.hudScale == value
        return Button { if enabled { settings.hudScale = value } } label: {
            Text(label)
                .font(.flame(size: 12, weight: selected ? .bold : .regular))
                .foregroundStyle(enabled ? .white : FlameColor.textSub.opacity(0.5))
                .pixelShadow()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .pixelBox(enabled ? .stone(selected: selected) : .disabled)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func hudNote(maxScale: Int, autoScale: Int, fullH: Int) -> String {
        // 다음 단계를 열려면 해상도를 얼마나 올려야 하는지 알려준다.
        if maxScale < 4,
           let need = JvmSettings.minResolutionPercent(forHudScale: maxScale + 1,
                                                       fullHeightPx: fullH),
           need > settings.resolutionScalePercent {
            return String(localized: "인벤토리·핫바가 커지고 터치 영역도 같이 커집니다. ")
                 + "\(maxScale + 1)배는 대형 상자가 잘려서 잠겨 있습니다 — "
                 + "렌더 해상도를 \(need)% 이상으로 올리면 열립니다."
        }
        return maxScale > autoScale
            ? String(localized: "인벤토리·핫바가 커지고 터치 영역도 같이 커집니다. 잘리는 단계는 잠겨 있습니다.")
            : String(localized: "지금 해상도에서는 자동값이 이미 최대입니다. 해상도를 올리면 더 큰 단계가 열립니다.")
    }
    private var memorySection: some View {
        Section("메모리", note: "기기 전체 \(JvmSettingsStore.totalRamMb)MB · 권장 상한 \(ceiling)MB") {
            sliderRow(
                .memory, String(localized: "최대 힙 (-Xmx)"),
                value: Binding(get: { Double(settings.maxHeapMb) },
                               set: { settings.maxHeapMb = Int($0) }),
                range: 512...Double(ceiling), step: 128,
                valueLabel: "\(settings.maxHeapMb)MB",
                // iOS 는 앱당 메모리 상한이 물리 메모리보다 훨씬 낮고 넘으면 경고 없이 죽는다.
                note: String(localized: "너무 높이면 iOS가 앱을 강제 종료합니다. 모드가 100개 넘는 팩은 기기 한도 안에서 2560MB까지 자동으로 올려서 실행해요.")
            )
            toggleRow(.recycle, String(localized: "G1 GC 사용"), String(localized: "일시 정지가 짧은 GC. 대부분 켜두는 게 좋습니다"),
                      isOn: $settings.useG1GC)
        }
    }

    private var gameplaySection: some View {
        Section("게임플레이") {
            sliderRow(
                .globe, String(localized: "렌더 거리"),
                value: Binding(get: { Double(settings.renderDistance) },
                               set: { settings.renderDistance = Int($0) }),
                range: 2...16, step: 1,
                valueLabel: "\(settings.renderDistance) 청크",
                note: String(localized: "첫 실행에만 적용됩니다. 이후엔 게임 안에서 바꾼 값이 유지돼요.")
            )
            sliderRow(
                .mouse, String(localized: "마우스 감도"),
                value: $settings.mouseSensitivity,
                range: 0.3...4, step: 0.1,
                valueLabel: String(format: "%.1f×", settings.mouseSensitivity),
                note: nil
            )
            toggleRow(.rocket, String(localized: "FPS 제한 해제"), String(localized: "260 FPS 상한 + VSync 끔"),
                      isOn: $settings.unlockFps)
            toggleRow(.cloud, String(localized: "구름 끄기"), String(localized: "구름 렌더를 꺼서 프레임을 확보합니다"),
                      isOn: $settings.disableClouds)
        }
    }

    /// JIT 페어링 파일 — 한 번 넣으면 앱이 키체인에 보관해서 재설치해도 살아남는다.
    private var pairingSection: some View {
        Section("JIT 페어링 파일",
                note: "StikDebug 가 JIT 를 켤 때 쓰는 파일입니다. 한 번만 넣으면 앱이 보관하고, "
                    + "앱을 다시 깔아도 알아서 되살립니다.") {
            HStack(spacing: 10) {
                (pairingReady ? PixelIcon.check : .warning).view(18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(pairingReady ? "보관됨" : "없음")
                        .font(.flame(size: Sizing.isTablet ? 14 : 12, weight: .semibold))
                        .foregroundStyle(FlameColor.textMain)
                    Text(pairingReady
                         ? "재설치해도 다시 넣지 않아도 됩니다."
                         : "맥에서 만든 페어링 파일을 골라 주세요.")
                        .font(.flame(size: Sizing.isTablet ? 12 : 10))
                        .foregroundStyle(FlameColor.textSub)
                }
                Spacer()
                Button(pairingReady ? "교체" : "가져오기") { showPairingPicker = true }
                    .buttonStyle(PixelButtonStyle(role: .stone, height: 36, expand: false))
            }
        }
        .onAppear { pairingReady = PairingFile.isReady }
        .sheet(isPresented: $showPairingPicker, onDismiss: {
            // 시트가 떠 있는 동안 알림을 띄우면 무시된다 — 완전히 닫힌 뒤에 결과를 알린다.
            switch pairingResult {
            case .imported:   pairingReady = true
            case .unreadable: pairingUnreadable = true
            case .notPairing: pairingError = true
            case nil:         break   // 고르지 않고 닫았다
            }
            pairingResult = nil
        }) {
            PairingDocumentPicker { url in
                // ⚠️ 내용으로 검사한다 — lockdown 페어 기록은 확장자가 같아도 터널이 거절한다.
                pairingResult = PairingFile.importFile(at: url)
                showPairingPicker = false
            }
            .ignoresSafeArea()
        }
    }

    private var advancedSection: some View {
        Section("고급", note: "한 줄에 하나씩. 무엇을 하는지 아는 경우에만 사용하세요.") {
            TextEditor(text: $settings.extraJvmArgs)
                .font(.flame(size: 12, design: .monospaced))
                .foregroundStyle(FlameColor.textMain)
                .scrollContentBackground(.hidden)
                .frame(height: 100)
                .padding(8)
                .pixelBox(.slot)
        }
    }

    // MARK: - 재사용 행

    /// 안드로이드가 SettingToggleRow / SettingSliderRow / 섹션 Column 을 화면마다 다시
    /// 만들던 걸 여기 세 개로 모았다.
    private struct Section<Content: View>: View {
        let title: String
        var note: String?
        @ViewBuilder let content: Content

        init(_ title: String, note: String? = nil, @ViewBuilder content: () -> Content) {
            self.title = title
            self.note = note
            self.content = content()
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.flame(size: Sizing.isTablet ? 16 : 13, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                    .pixelShadow()
                if let note {
                    Text(note)
                        .font(.flame(size: Sizing.isTablet ? 12 : 10))
                        .foregroundStyle(FlameColor.textSub)
                }
                content
            }
            .padding(Sizing.pick(16, 12, 9))
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(.panel)
        }
    }

    private func toggleRow(_ icon: PixelIcon, _ title: String, _ subtitle: String,
                           isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 10) {
                icon.view(18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.flame(size: 14, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                    Text(subtitle).font(.flame(size: 11)).foregroundStyle(FlameColor.textSub)
                }
            }
        }
        .toggleStyle(PixelToggleStyle())
        .padding(.horizontal, 14).padding(.vertical, 10)
        .pixelBox(.slot)
    }

    private func sliderRow(_ icon: PixelIcon, _ title: String, value: Binding<Double>,
                           range: ClosedRange<Double>, step: Double,
                           valueLabel: String, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                icon.view(18)
                Text(title).font(.flame(size: 14, weight: .bold))
                    .foregroundStyle(FlameColor.textMain)
                Spacer()
                Text(valueLabel)
                    .font(.flame(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(FlameColor.primary)
            }
            PixelSlider(value: value, in: range, step: step)
            if let note {
                Text(note).font(.flame(size: 10)).foregroundStyle(FlameColor.textSub)
            }
        }
        .padding(14)
        .pixelBox(.slot)
    }

    private func flashSaved() {
        saved = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            saved = false
        }
    }
}

/// 페어링 파일 선택기. SwiftUI 의 `.fileImporter` 대신 쓴다.
///
/// ⚠️ `.fileImporter` 는 원본을 **제자리에서** 열어 준다(asCopy: false). ESign 처럼 앱을 다시
///    서명하는 도구로 설치하면 그 파일을 읽을 권한이 안 따라와 가져오기가 실패하는 경우가 있다.
///    `asCopy: true` 는 시스템이 복사본을 앱 안에 넣어 주므로 그 권한이 필요 없다
///    (StikDebug 도 같은 이유로 모든 선택기를 asCopy 로 바꿔 쓴다).
private struct PairingDocumentPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(
            forOpeningContentTypes: [.propertyList, .data], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            if let url = urls.first { onPick(url) }
        }
    }
}
