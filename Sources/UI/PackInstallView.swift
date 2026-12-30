import SwiftUI

/// 모드팩 설치 창 — 전체 진행 막대와, 끝날 때 적용할 성능 설정.
struct PackInstallView: View {
    @Bindable var job: PackInstall

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            ViewThatFits(in: .vertical) {
                panel
                ScrollView { panel }
            }
            .frame(maxWidth: 460)
            .padding(12)
            .accessibilityAddTraits(.isModal)
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 4) {
                Text("모드팩 설치 중").font(.flame(size: 16, weight: .bold))
                    .foregroundStyle(FlameColor.primary).pixelShadow()
                Text(job.name).font(.flame(size: 12)).foregroundStyle(FlameColor.textMain).lineLimit(1)
            }
            .frame(maxWidth: .infinity)

            VStack(alignment: .leading, spacing: 4) {
                ProgressRow(progress: job.progress, fraction: job.fraction)
                // 파일 이름이 없는 단계에서도 자리를 지켜 창 크기가 흔들리지 않게 한다.
                Text(job.progress.fileName.isEmpty ? " " : job.progress.fileName)
                    .font(.flame(size: 9)).foregroundStyle(FlameColor.textSub)
                    .lineLimit(1).truncationMode(.middle)
            }

            VStack(alignment: .leading, spacing: 10) {
                toggle("셰이더 끄기", "폰에서 프레임을 가장 많이 먹는 기능이에요", $job.tuning.disableShaders)
                toggle("FPS 30 고정", "발열과 끊김을 줄입니다", $job.tuning.lockFps30)
                Text("설치가 끝날 때 적용됩니다. 나중에 게임 안에서 바꿀 수 있어요.")
                    .font(.flame(size: 10)).foregroundStyle(FlameColor.textSub)
            }
            .padding(12)
            .pixelBox(.slot)

            Button("숨기고 계속 설치") { job.isHidden = true }
                .buttonStyle(PixelButtonStyle(role: .stone, height: 40))
        }
        .padding(16)
        .pixelBox(.panel)
        .background(PixelBackground().clipped())
    }

    private func toggle(_ title: LocalizedStringKey, _ note: LocalizedStringKey, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.flame(size: 12, weight: .bold)).foregroundStyle(FlameColor.textMain)
                Text(note).font(.flame(size: 10)).foregroundStyle(FlameColor.textSub)
            }
        }
        .toggleStyle(PixelToggleStyle())
    }
}
