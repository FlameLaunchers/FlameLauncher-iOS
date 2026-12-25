import SwiftUI

/// 마인크래프트 부팅 중 표시되는 풀스크린 로딩 오버레이.
/// 안드로이드 `MinecraftBootOverlay` 이식 — 게임 표면 위에 얹혀 첫 프레임까지 화면을 가린다.
struct BootOverlayView: View {
    let modCount: Int
    let error: String?
    /// 실패했을 때만 쓴다. 부팅 중에는 나가는 버튼을 두지 않는다 — JVM 은 한 번 띄우면
    /// 취소할 수 없어서, 눌러도 화면만 닫히고 게임은 뒤에서 계속 돈다.
    let onClose: () -> Void

    /// 모드팩이면 첫 실행이 오래 걸린다 — 모드 수로 대기 시간을 안내한다.
    private var maxDelayMinutes: Int { max(1, modCount / 25) }

    var body: some View {
        ZStack {
            PixelBackground()

            VStack(alignment: .leading, spacing: 14) {
                if let error {
                    PixelLabel("게임을 시작할 수 없어요", icon: .warning, size: 18)
                        .font(.flame(size: Sizing.isCompact ? 13 : 16, weight: .bold))
                        .foregroundStyle(FlameColor.textMain)
                    // 짧은 오류에 빈 공간이 남지 않게, 넘칠 때만 스크롤로 바꾼다.
                    ViewThatFits(in: .vertical) {
                        message(error)
                        ScrollView { message(error) }
                    }
                    Button("돌아가기", action: onClose)
                        .buttonStyle(PixelButtonStyle())
                } else {
                    HStack(spacing: Sizing.isCompact ? 10 : 18) {
                        PixelSpinner(size: 36)
                        VStack(alignment: .leading, spacing: Sizing.isCompact ? 4 : 6) {
                            Text("마인크래프트를 시작하는 중")
                                .font(.flame(size: Sizing.isCompact ? 12 : 16, weight: .bold))
                                .foregroundStyle(FlameColor.textMain)
                                .pixelShadow()
                            Text(modCount > 0
                                 ? String(localized: "모드 \(modCount)개를 불러오는 중이에요. 첫 실행은 최대 \(maxDelayMinutes)분 정도 걸릴 수 있어요.")
                                 : String(localized: "잠시만 기다려 주세요."))
                                .font(.flame(size: Sizing.isCompact ? 9 : 12))
                                .foregroundStyle(FlameColor.textSub)
                        }
                    }
                }
            }
            .padding(.horizontal, Sizing.isCompact ? 14 : 24)
            .padding(.vertical, Sizing.isCompact ? 14 : 22)
            .pixelBox(.panel)
            // 폭 제한은 카드 **바깥**에 건다. 안쪽에 걸면 문구가 짧아도 카드가 420 까지
            // 늘어나 양옆이 빈다.
            .frame(maxWidth: 420)
            .padding(20)
        }
    }

    private func message(_ error: String) -> some View {
        Text(error)
            .font(.flame(size: Sizing.isCompact ? 10 : 12))
            .foregroundStyle(FlameColor.textSub)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
