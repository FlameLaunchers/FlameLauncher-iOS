import Foundation
import Observation

/// 설치가 끝날 때 인스턴스에 적용할 선택.
struct PackTuning: Sendable, Equatable {
    var disableShaders = true
    var lockFps30 = true
}

/// 진행 중인 모드팩 설치 하나.
@Observable
@MainActor
final class PackInstall {
    let itemId: String
    let name: String
    var tuning = PackTuning()
    /// 창만 닫은 상태. 설치는 계속된다.
    var isHidden = false
    private(set) var progress = DownloadProgress(phase: .downloadingPack)
    /// 전체 진행률(0~1).
    private(set) var fraction: Double = 0

    init(itemId: String, name: String) {
        self.itemId = itemId
        self.name = name
    }

    /// ⚠️ 보고는 여러 작업에서 뒤섞여 온다. 막대가 뒤로 가지 않게 더 큰 값만 받는다.
    func update(_ p: DownloadProgress) {
        progress = p
        fraction = max(fraction, Self.overall(p))
    }

    /// 단계별 진행률을 전체 막대의 한 구간으로 옮긴다.
    /// 구간 크기는 받는 양에 대략 맞춘 어림이다(모드가 가장 오래 걸린다).
    nonisolated static func overall(_ p: DownloadProgress) -> Double {
        let span: (from: Double, to: Double)
        switch p.phase {
        case .idle, .error:         return 0
        case .downloadingPack:      span = (0, 0.15)
        case .fetchingManifest:     span = (0.15, 0.15)
        case .downloadingClient:    span = (0.15, 0.18)
        case .downloadingLibraries: span = (0.18, 0.24)
        case .downloadingAssets:    span = (0.24, 0.40)
        case .installingLoader:     span = (0.40, 0.45)
        case .downloadingMods:      span = (0.45, 0.95)
        case .unpacking:            span = (0.95, 0.95)
        case .done:                 return 1
        }
        return span.from + (span.to - span.from) * min(max(p.fraction, 0), 1)
    }
}
