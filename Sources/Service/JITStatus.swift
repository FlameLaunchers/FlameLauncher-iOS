import Foundation
import Observation
import UIKit

/// JIT 상태와 활성화 흐름. PojavLauncher iOS 의 `invokeAfterJITEnabled:` 에 해당한다.
///
/// 게임을 띄우기 전에 반드시 `enable()` 이 true 를 돌려줘야 한다. JIT 없이 JVM 을 띄우면
/// 코드 캐시를 잡지 못해 부팅 중에 죽거나, 떠도 5 FPS 도 안 나온다.
@Observable
@MainActor
final class JITStatus {
    static let shared = JITStatus()

    /// 어떤 경로로 JIT 를 켤 수 있는지.
    enum Method {
        /// 이미 켜져 있다 (Xcode 실행 중 / 탈옥 / dynamic-codesigning).
        case alreadyOn
        /// TrollStore 가 URL 스킴으로 켜준다.
        case trollStore
        /// 같은 Wi-Fi 의 AltServer 에 붙어 켠다.
        case altServer
        /// StikDebug / SideStore 를 URL 스킴으로 불러 자동으로 켠다.
        /// (Amethyst 의 `invokeAfterJITEnabled:` 와 같은 방식)
        case debugger
        /// 자동 호출이 실패했다 — 사용자가 직접 붙여야 한다.
        case manual
        /// 서명에 get-task-allow 가 없어 어떤 방법으로도 못 켠다.
        case impossible
        /// 디버거는 붙었지만 커널이 실행 권한을 내주지 않는 상태(iOS 26.6 실측).
        case blocked

        var title: String {
            switch self {
            case .alreadyOn:   return String(localized: "JIT 켜짐")
            case .trollStore:  return String(localized: "TrollStore 로 JIT 켜기")
            case .altServer:   return String(localized: "AltServer 로 JIT 켜기")
            case .debugger:    return String(localized: "JIT 를 켜는 중")
            case .manual:      return String(localized: "디버거 연결을 기다리는 중")
            case .impossible:  return String(localized: "이 서명으로는 JIT 를 켤 수 없습니다")
            case .blocked:     return String(localized: "이 기기에서는 JIT 를 쓸 수 없습니다")
            }
        }

        var detail: String {
            switch self {
            case .alreadyOn:
                return String(localized: "바로 실행할 수 있어요.")
            case .trollStore:
                return String(localized: "TrollStore 로 전환됐다가 자동으로 돌아옵니다. 별도 조작은 필요 없어요.")
            case .altServer:
                return String(localized: "컴퓨터의 AltServer 와 같은 Wi-Fi 에 있어야 합니다. 찾는 중…")
            case .debugger:
                return """
                JIT 도우미(FlameJIT 또는 StikDebug)로 자동 전환됐다가 곧 돌아옵니다.
                스크립트를 같이 보내므로 도우미에서 고를 것은 없습니다.
                StikDebug 가 확인 창을 띄우면 허용해 주세요. 그냥 돌아왔다면 '다시 확인'을 누르세요.
                """
            case .manual:
                return """
                기기에서 StikDebug 를 열고 FlameLauncher 를 선택해 JIT 를 켜주세요.
                켜지는 즉시 이 화면이 자동으로 넘어갑니다.

                • iOS 17.4 ~ 26: StikDebug (최초 1회만 컴퓨터로 페어링)
                • iOS 17.0 ~ 17.3: SideJITServer (컴퓨터 + 같은 Wi-Fi)
                """
            case .impossible:
                return """
                앱이 get-task-allow 없이 서명돼 있어서 디버거를 붙일 수 없습니다.
                개발용 인증서(무료 Apple ID 포함)로 다시 서명하거나 TrollStore 로 설치하세요.
                UDID 를 쓰지 않는 서명 서비스(배포 인증서)로는 불가능합니다.
                """
            case .blocked:
                return """
                디버거는 붙어 있습니다(CS_DEBUGGED). 그런데 커널이 실행 권한을 주지 않습니다.

                iPhone 15 / iOS 26.6 에서 직접 재본 결과입니다:
                • mmap(MAP_JIT)         → EPERM (dynamic-codesigning 권한이 있어야 함)
                • mmap(rwx)             → cur=rw- 로 깎임 (max 에만 x 가 남음)
                • 코드를 쓴 뒤 mprotect → cur=r--, max 에서도 x 가 사라짐
                • vm_protect(set_max)   → KERN_PROTECTION_FAILURE

                Xcode 로 디버거를 계속 붙여둬도, StikDebug 으로 켜도 똑같았습니다.
                내가 쓴 코드가 들어있는 페이지는 실행 권한을 받지 못합니다.

                JVM 은 코드 캐시에 스텁을 만들어 실행해야 하므로, 이 상태로는 부팅
                0.2 초 만에 StubRoutines::call_stub 에서 SIGBUS 로 죽습니다.

                남은 방법은 dynamic-codesigning 권한을 주는 설치 경로뿐입니다:
                • TrollStore 로 설치
                • 탈옥 기기
                """
            }
        }
    }

    private(set) var isEnabled = false
    private(set) var isWorking = false
    /// 자동 경로가 실패했을 때 그 사유. 기다리기는 계속한다.
    private(set) var failureMessage: String?

    private(set) var installType = "Unknown"
    private(set) var isDebuggable = false
    private(set) var method: Method = .manual

    var diagnostics: String { FlameNativeDiagnostics() }

    private var waiter: Task<Bool, Never>?

    private init() {
        refresh()
        // 앱이 다시 활성화될 때마다 다시 읽는다. StikDebug 를 다녀온 직후가 여기고,
        // 백그라운드에 오래 있으면 디버거가 떨어져 CS_DEBUGGED 가 풀리기도 한다.
        // 그 상태로 게임을 띄우면 코드 캐시 첫 명령에서 SIGBUS 로 죽는다.
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(
                named: UIApplication.didBecomeActiveNotification) {
                await self?.refresh()
            }
        }
    }

    /// CS_DEBUGGED 는 켜졌는데 커널이 실행 권한을 안 주는 상태.
    /// 이때 진행하면 JVM 이 반드시 SIGBUS 로 죽으므로 실행을 **막는다**.
    private(set) var mayBeBlocked = false

    /// JIT 는 켜졌는데 스크립트를 돌려 줄 디버거가 이미 떨어진 상태(iOS 26+ · TXM).
    /// StikDebug 에서 스크립트 없이 켜면 이렇게 된다. 사용자는 분명히 켰으므로, 이유를
    /// 말해 주지 않으면 "켰는데 안 켜졌다고 한다" 로만 보인다.
    private(set) var debuggerLeft = false

    /// 어떤 경로로 켤지 고른다. 기기 상태를 읽지 않는 순수 함수라 테스트에서 직접 부른다.
    nonisolated static func pickMethod(
        enabled: Bool, blocked: Bool, trollStore: Bool, debuggable: Bool,
        flameJIT: Bool, stikDebug: Bool, altServer: Bool
    ) -> Method {
        if enabled { return .alreadyOn }
        // 디버거는 붙었는데 실행 권한이 없다 — 기다려도 달라지지 않는다.
        if blocked { return .blocked }

        if trollStore { return .trollStore }
        if !debuggable { return .impossible }
        // ⚠️ 기기 안에서 끝나는 도구(FlameJIT · StikDebug)가 **AltServer 보다 먼저**다.
        //    `altServer` 는 "AltServer 를 찾았다"가 아니라 "AltKit 이 번들에 있다"는 뜻이고,
        //    배포본에는 AltKit 이 늘 들어 있다 — 즉 항상 true 다. 예전에는 FlameJIT 만 앞에
        //    둬서, 페어링 파일을 못 넣은 사용자는 StikDebug 가 깔려 있어도 스크립트를
        //    받지 못한 채 있지도 않은 AltServer 를 찾다가 멈췄다.
        if flameJIT || stikDebug { return .debugger }
        if altServer { return .altServer }
        // 부를 도구가 없다 — 요청이 실패하면서 .manual 안내로 넘어간다(enable 참고).
        return .debugger
    }

    func refresh() {
        // ⚠️ CS_DEBUGGED 만 보고 "켜짐" 이라고 하면 안 된다. iOS 26.6 에서는 플래그가
        //    서 있어도 커널이 실행 권한을 내주지 않는다(실측) — 그대로 진행하면 JVM 이
        //    코드 캐시 첫 명령에서 SIGBUS 로 죽는다. 실제 권한까지 확인해야 한다.
        let flagOn = FlameNativeIsJITEnabled()
        let canExecute = FlameNativeHasExecutableMemory()
        isEnabled = flagOn && canExecute
        mayBeBlocked = flagOn && !canExecute
        installType = FlameNativeInstallType()
        isDebuggable = FlameNativeIsDebuggable()
        debuggerLeft = FlameNativeDebuggerLeft()

        let stikDebug = FlameNativeStikDebugAvailable()
        method = Self.pickMethod(
            enabled: isEnabled, blocked: mayBeBlocked,
            trollStore: FlameNativeHasTrollStoreJIT(), debuggable: isDebuggable,
            flameJIT: FlameNativeFlameJITAvailable(), stikDebug: stikDebug,
            altServer: FlameNativeAltServerAvailable()
        )

        FlameNativeJITNote("refresh: 경로=\(method) 플래그=\(flagOn) 실행권한=\(canExecute) "
                           + "디버거떨어짐=\(debuggerLeft) StikDebug=\(stikDebug) "
                           + "디버그가능=\(isDebuggable) 설치=\(installType)")
    }

    /// JIT 가 켜질 때까지 기다린다. 자동으로 켤 수 있는 경로가 있으면 먼저 시도한다.
    /// - Returns: 켜졌으면 true, 취소했으면 false.
    /// - Parameter deadline: 여기까지도 안 켜지면 포기한다. nil 이면 사용자가 취소할 때까지 기다린다
    ///   (게임 실행 게이트는 화면에 사유를 띄워 두고 기다리는 게 맞다).
    func enable(deadline: ContinuousClock.Instant? = nil) async -> Bool {
        refresh()
        if isEnabled { return true }

        // 기다린다고 풀리는 상태가 아니다 — 권한 자체가 없다.
        if method == .blocked || method == .impossible { return false }

        isWorking = true
        failureMessage = nil
        defer { isWorking = false }

        // ⚠️ iOS 는 **비활성 상태의 openURL 을 조용히 버린다.** 앱이 막 떴을 때가 정확히
        //    그 타이밍이라, 런처를 껐다 켜면 JIT 요청이 나가지도 않고 사라졌다
        //    (그래서 "종종" 안 붙었다 — 뜨는 속도에 따라 갈렸다).
        //    실패해도 에러가 없어서 화면에는 그냥 스피너만 돈다.
        await waitUntilActive()

        FlameNativeJITNote("경로=\(method) 플래그=\(FlameNativeIsJITEnabled()) 실행권한=\(FlameNativeHasExecutableMemory()) 디버그가능=\(isDebuggable)")

        switch method {
        case .trollStore:
            _ = FlameNativeRequestTrollStoreJIT()
        case .altServer:
            await requestAltServer()
        case .debugger:
            if !FlameNativeRequestDebuggerJIT() {
                method = .manual
                failureMessage = String(localized: "JIT 도구를 호출하지 못했습니다. StikDebug 를 직접 열어주세요.")
            }
        case .manual, .impossible, .blocked, .alreadyOn:
            break
        }

        // 어떤 경로든 결국 CS_DEBUGGED 가 서기를 기다린다.
        // (TrollStore 는 앱 전환 후, AltServer 는 응답 후, 수동은 사용자가 붙인 뒤)
        let task = Task { await waitUntilEnabled(deadline: deadline) }
        waiter = task
        let result = await task.value
        waiter = nil
        refresh()
        return result
    }

    /// 앱이 foreground-active 가 될 때까지 기다린다(최대 5초).
    /// 여기서 막히면 어차피 URL 도 못 열고 사용자도 화면을 못 본다.
    private func waitUntilActive() async {
        let limit = ContinuousClock.now.advanced(by: .seconds(5))
        while UIApplication.shared.applicationState != .active, ContinuousClock.now < limit {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// 사용자가 "다시 확인"을 눌렀을 때 — 자동 경로를 한 번 더 시도한다.
    func retry() async {
        refresh()
        guard !isEnabled else { return }
        if method == .altServer {
            isWorking = true
            await requestAltServer()
            isWorking = false
        } else if method == .trollStore {
            _ = FlameNativeRequestTrollStoreJIT()
        } else if method == .debugger {
            failureMessage = FlameNativeRequestDebuggerJIT()
                ? nil : String(localized: "JIT 도구를 호출하지 못했습니다. StikDebug 를 직접 열어주세요.")
        }
        refresh()
    }

    func cancel() {
        waiter?.cancel()
        waiter = nil
        FlameNativeStopAltServerDiscovery()
    }

    private func requestAltServer() async {
        let message: String? = await withCheckedContinuation { continuation in
            FlameNativeRequestAltServerJIT { success, message in
                continuation.resume(returning: success ? nil : (message ?? String(localized: "AltServer 연결 실패")))
            }
        }
        failureMessage = message
    }

    /// 200ms 마다 확인한다 — PojavLauncher iOS 와 같은 주기.
    /// 폴링인 이유: 어느 경로로 켜지든 커널 플래그가 서는 시점을 알려주는 알림이 없다.
    private func waitUntilEnabled(deadline: ContinuousClock.Instant?) async -> Bool {
        while !(FlameNativeIsJITEnabled() && FlameNativeHasExecutableMemory()) {
            if Task.isCancelled { return false }
            // 시작 시 확보처럼 화면에 아무것도 안 띄운 경로는 무한히 돌면 안 된다.
            if let deadline, ContinuousClock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return true
    }
}
