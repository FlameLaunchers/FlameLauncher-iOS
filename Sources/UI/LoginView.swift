import SafariServices
import SwiftUI

/// 로그인 화면. 앱이 코드를 받아 보여주고, 로그인은 브라우저에서 한다(`DeviceCode`).
///
/// 앱은 가로 전용이라 왼쪽에 안내, 오른쪽에 지금 할 일을 둔다.
struct LoginView: View {
    @Environment(AuthStore.self) private var auth
    @State private var browser: BrowserPage?
    @State private var copied = false

    var body: some View {
        ZStack {
            PixelBackground()

            HStack(spacing: Sizing.pick(56, 28, 18)) {
                LoginGuide(phase: auth.phase, onWebLogin: auth.startWebLogin)
                    .frame(width: Sizing.pick(360, 280, 240), alignment: .leading)   // 고정폭 — 상태가 바뀌어도 카드가 안 움직인다
                card
                    .frame(maxWidth: Sizing.pick(480, 420, 380))
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .overlay(alignment: .topTrailing) {
            PixelIconButton(icon: .cross, label: "닫기", action: auth.dismissLogin)
            .padding(8)
        }
        .preferredColorScheme(.dark)
        .fullScreenCover(item: $browser) { page in
            SafariPage(url: page.url) { browser = nil }.ignoresSafeArea()
        }
        .onChange(of: auth.phase) { _, phase in
            copied = false
            // 승인이 끝났거나 코드가 죽었으면 브라우저에 더 볼 것이 없다.
            if case .waiting = phase {} else { browser = nil }
        }
        .task(id: auth.phase) {
            guard case .done = auth.phase else { return }
            try? await Task.sleep(for: .seconds(1.4))
            if !Task.isCancelled { auth.dismissLogin() }
        }
    }

    // MARK: - 오른쪽 카드

    private var card: some View {
        Group {
            switch auth.phase {
            case .requestingCode:
                VStack(spacing: 14) {
                    PixelSpinner(size: 36)
                    Text("코드를 받는 중…").font(.flame(size: 13)).foregroundStyle(FlameColor.textSub)
                }
            case .waiting(let code, let deadline):
                waiting(code, deadline: deadline)
            case .signingIn(let step):
                LoginSteps(current: step)
            case .done(let username):
                done(username)
            case .failed(let message):
                failed(message)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 236)
        .padding(Sizing.pick(28, 20, 16))
        .pixelBox(.panel)
        .animation(.easeOut(duration: 0.2), value: auth.phase)
    }

    private func waiting(_ code: DeviceCode, deadline: Date) -> some View {
        VStack(spacing: 14) {
            HStack {
                Text("로그인 코드").font(.flame(size: 13, weight: .semibold))
                    .foregroundStyle(FlameColor.textMain)
                Spacer()
                HStack(spacing: 4) {
                    PixelIcon.clock.view(14)
                    Text(timerInterval: Date.now...max(deadline, .now), countsDown: true).monospacedDigit()
                }
                .font(.flame(size: 12))
                .foregroundStyle(FlameColor.textSub)
            }

            CodeCells(code: code.userCode)

            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = code.userCode
                    copied = true
                } label: {
                    PixelLabel(copied ? "복사됨" : "복사", icon: copied ? .check : .copy)
                }
                .buttonStyle(PixelButtonStyle(role: .stone, height: 48))
                .frame(width: 112)
                Button {
                    if let url = code.browserURL { browser = BrowserPage(url: url) }
                } label: {
                    PixelLabel("브라우저에서 로그인", icon: .globe, size: 16)
                }
                .buttonStyle(PixelButtonStyle(height: 48))
            }

            HStack(spacing: 8) {
                PixelSpinner(size: 16)
                Text("승인을 기다리는 중…")
            }
            .font(.flame(size: 12))
            .foregroundStyle(FlameColor.textSub)

            Text("다른 기기에서는 \(code.typedAddress) 에 코드를 입력하세요.")
                .font(.flame(size: 11))
                .foregroundStyle(FlameColor.textSub)
                .multilineTextAlignment(.center)
        }
    }

    private func done(_ username: String) -> some View {
        VStack(spacing: 12) {
            AsyncImage(url: auth.session?.faceURL) { image in
                image.resizable().interpolation(.none)   // 스킨은 픽셀 아트 — 보간 끄기
            } placeholder: {
                Text(username.prefix(1).uppercased())
                    .font(.flame(size: 26, weight: .bold, design: .monospaced))
                    .foregroundStyle(FlameColor.light)
            }
            .frame(width: 64, height: 64)
            .padding(2 * PixelBox.unit)
            .pixelBox(.slot)

            Text(username).font(.flame(size: 18, weight: .bold)).foregroundStyle(FlameColor.textMain)
            PixelLabel("로그인했습니다", icon: .check)
                .font(.flame(size: 13)).foregroundStyle(FlameColor.green)
        }
    }

    private func failed(_ message: String) -> some View {
        VStack(spacing: 14) {
            PixelIcon.warning.view(36)
            Text(message)
                .font(.flame(size: 14))
                .foregroundStyle(FlameColor.textMain)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("새 코드로 다시 시도", action: auth.startDeviceLogin)
                .buttonStyle(PixelButtonStyle(height: 48))
        }
    }
}

// MARK: - 조각

/// 왼쪽 안내. 할 일 세 줄과 보조 로그인 버튼.
private struct LoginGuide: View {
    let phase: LoginPhase
    let onWebLogin: () -> Void

    /// 토큰을 처리하는 동안과 끝난 뒤에는 다른 방법으로 바꿀 이유가 없다.
    private var canSwitch: Bool {
        switch phase {
        case .signingIn, .done: return false
        default: return true
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Sizing.pick(18, 12, 10)) {
            PixelatedImage(name: "logo", size: Sizing.pick(64, 48, 42))
                .accessibilityHidden(true)
            Text("Microsoft 계정으로 로그인")
                .font(.flame(size: Sizing.pick(24, 20, 16), weight: .bold))
                .foregroundStyle(FlameColor.textMain)
                .pixelShadow()
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: Sizing.pick(12, 8, 7)) {
                row(1, "브라우저를 엽니다. 코드는 자동으로 들어갑니다.")
                row(2, "마인크래프트를 산 계정으로 로그인합니다.")
                row(3, "승인하면 이 화면이 알아서 마무리합니다.")
            }

            Button(action: onWebLogin) {
                Text("다른 방법으로 로그인")
                    .font(.flame(size: 13))
                    .underline()
                    .foregroundStyle(FlameColor.textSub)
                    .frame(minHeight: 36)
                    .flameTappable()
            }
            .opacity(canSwitch ? 1 : 0)
            .disabled(!canSwitch)
        }
    }

    private func row(_ number: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.flame(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(FlameColor.accent)
            Text(text)
                .font(.flame(size: Sizing.pick(15, 13, 12)))
                .foregroundStyle(FlameColor.textSub)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 코드를 한 글자씩 칸에 넣는다. 구분 기호를 넣으면 그것까지 따라 치게 된다.
private struct CodeCells: View {
    let code: String

    var body: some View {
        let letters = Array(code)
        let half = letters.count / 2
        HStack(spacing: 13) {
            cells(letters.prefix(half))
            cells(letters.suffix(letters.count - half))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: letters.map(String.init).joined(separator: " ")))
    }

    private func cells(_ letters: ArraySlice<Character>) -> some View {
        HStack(spacing: 5) {
            ForEach(letters.indices, id: \.self) { index in
                Text(String(letters[index]))
                    .font(.flame(size: 24, weight: .bold, design: .monospaced))
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(FlameColor.light)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .pixelBox(.slot)
            }
        }
    }
}

/// 승인 뒤의 단계. 어디서 멈췄는지 보여야 제보를 받을 수 있다.
private struct LoginSteps: View {
    let current: LoginStep

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(LoginStep.allCases, id: \.self) { step in
                HStack(spacing: 12) {
                    Group {
                        if step.rawValue < current.rawValue {
                            PixelIcon.check.view(18)
                        } else if step == current {
                            PixelSpinner(size: 16)
                        } else {
                            Rectangle().fill(FlameColor.bgBorder).frame(width: 8, height: 8)
                        }
                    }
                    .frame(width: 22, height: 22)
                    Text(title(step))
                        .font(.flame(size: 15, weight: step == current ? .semibold : .regular))
                        .foregroundStyle(step.rawValue <= current.rawValue ? FlameColor.textMain
                                                                           : FlameColor.textSub)
                }
            }
        }
    }

    private func title(_ step: LoginStep) -> LocalizedStringKey {
        switch step {
        case .microsoft: "Microsoft 계정 확인"
        case .xbox: "Xbox Live 인증"
        case .minecraft: "마인크래프트 인증"
        case .profile: "프로필 확인"
        }
    }
}

// MARK: - 브라우저

private struct BrowserPage: Identifiable {
    let url: URL
    var id: URL { url }
}

/// 사파리를 앱 위에 띄운다. 앱이 앞에 남아 있으므로 승인되는 즉시 알아채고 닫을 수 있다.
/// 입력하는 내용은 앱이 볼 수 없다(별도 프로세스).
private struct SafariPage: UIViewControllerRepresentable {
    let url: URL
    let onClose: () -> Void

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.preferredBarTintColor = UIColor(FlameColor.bgSurface)
        controller.preferredControlTintColor = UIColor(FlameColor.light)
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onClose: onClose) }

    final class Coordinator: NSObject, SFSafariViewControllerDelegate {
        private let onClose: () -> Void
        init(onClose: @escaping () -> Void) { self.onClose = onClose }
        func safariViewControllerDidFinish(_ controller: SFSafariViewController) { onClose() }
    }
}
