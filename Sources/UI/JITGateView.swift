import SwiftUI

/// 게임을 띄우기 전에 JIT 를 켜는 화면. PojavLauncher iOS 의 "JIT 대기" 알림에 해당하지만,
/// 그냥 기다리게만 두지 않고 **왜 필요한지와 지금 쓸 수 있는 방법**을 같이 보여준다.
///
/// 자동 경로(TrollStore / AltServer)가 있으면 진입하자마자 시도하고, 어느 쪽이든 켜지는
/// 즉시 자동으로 넘어간다.
struct JITGateView: View {
    @Environment(JITStatus.self) private var jit
    let onCancel: () -> Void

    var body: some View {
        ZStack {
            PixelBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    statusCard
                    if jit.debuggerLeft {
                        failureCard(String(localized: "JIT 는 켜졌지만 스크립트 없이 켜져서 디버거가 바로 떨어졌습니다. 이 기기는 게임이 뜰 때까지 스크립트가 붙어 있어야 합니다. '다시 확인'을 누르면 스크립트를 실어 다시 요청합니다."))
                    }
                    if let failure = jit.failureMessage { failureCard(failure) }
                    diagnosticsCard
                    buttons
                }
                .padding(Sizing.isCompact ? 16 : 24)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            PixelLabel("JIT 가 필요합니다", icon: .bolt, size: 20)
                .font(.flame(size: Sizing.isCompact ? 17 : 20, weight: .bold))
                .foregroundStyle(FlameColor.textMain)
            // 왜 필요한지 한 줄로 — 이게 없으면 사용자는 "왜 이 화면이 뜨지"만 남는다.
            Text("iOS 는 앱이 실행 중에 코드를 만들지 못하게 막습니다. 자바는 그 방식으로 도는 언어라, "
                 + String(localized: "이 제한을 풀지 않으면 마인크래프트가 뜨지 않거나 5 FPS 도 안 나옵니다."))
                .font(.flame(size: Sizing.isCompact ? 11 : 13))
                .foregroundStyle(FlameColor.textSub)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if jit.isWorking {
                    PixelSpinner()
                } else {
                    (jit.method == .impossible ? PixelIcon.cross : .clock).view(22)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(jit.method.title)
                        .font(.flame(size: 14, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                    Text("설치 유형: \(jit.installType)")
                        .font(.flame(size: 11))
                        .foregroundStyle(FlameColor.textSub)
                }
                Spacer()
            }
            Text(jit.method.detail)
                .font(.flame(size: 12))
                .foregroundStyle(FlameColor.textSub)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .pixelBox(.panel)
    }

    private func failureCard(_ message: String) -> some View {
        PixelLabel(verbatim: message, icon: .warning, size: 18)
            .font(.flame(size: 12))
            .foregroundStyle(FlameColor.red)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pixelBox(.notice)
    }

    private var diagnosticsCard: some View {
        DisclosureGroup {
            Text(jit.diagnostics)
                .font(.flame(size: 11, design: .monospaced))
                .foregroundStyle(FlameColor.textSub)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        } label: {
            Text("진단 정보")
                .font(.flame(size: 12, weight: .bold))
                .foregroundStyle(FlameColor.textMain)
        }
        .tint(FlameColor.primary)
        .padding(14)
        .pixelBox(.slot)
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if jit.method != .impossible {
                Button {
                    Task { await jit.retry() }
                } label: {
                    Text(jit.method == .altServer ? "AltServer 다시 찾기" : "다시 확인")
                }
                .buttonStyle(PixelButtonStyle(height: 46))
                // ⚠️ 기다리는 동안에도 다시 보낼 수 있어야 한다. 예전에는 isWorking 이면 잠갔는데
                //    그 값은 JIT 가 켜질 때까지 계속 true 라, StikDebug 의 확인 창을 놓치고
                //    돌아온 사용자가 다시 요청할 방법이 없었다.
                .disabled(jit.isWorking && jit.method == .altServer)
            }

            Button("돌아가기", action: onCancel)
                .buttonStyle(PixelButtonStyle(role: .stone))
        }
    }
}
