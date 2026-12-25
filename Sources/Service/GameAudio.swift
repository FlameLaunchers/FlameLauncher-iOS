import AVFAudio
import UIKit

/// 게임 소리가 **어디로** 나갈지 정하고, 끊긴 소리를 되살린다.
///
/// 게임 소리는 번들된 OpenAL Soft 1.20.1 이 RemoteIO 로 낸다. 그런데 앱이 오디오 세션을
/// 한 번도 설정하지 않아 iOS 기본값(`soloAmbient`)으로 돌고 있었다. 그래서:
///  1) 무음 모드면 내장 스피커에서 소리가 안 났다.
///  2) 이어폰·블루투스가 붙어 있으면 늘 그쪽으로만 나갔다.
///  3) 다른 소리가 끼어들면 iOS 가 RemoteIO 를 멈추는데, OpenAL 에는 이를 다시 켜는 코드가
///     없어 게임을 끌 때까지 무음이었다(실측 아이폰 15 / 26.4.1: 시작 7초 만에 끊김).
final class GameAudio {
    static let shared = GameAudio()

    /// 이어폰·블루투스가 있어도 내장 스피커로 낼지. 인게임 메뉴에서 바꾼다.
    static let builtInOnlyKey = "flame.audio.builtInOnly"
    static var builtInOnly: Bool {
        UserDefaults.standard.object(forKey: builtInOnlyKey) as? Bool ?? true
    }

    /// 세션 호출은 수백 ms 걸릴 수 있고 OpenAL 정지는 믹싱 스레드를 기다린다 — 메인에서 안 한다.
    private let queue = DispatchQueue(label: "flame.audio")
    private var started = false
    /// iOS 가 소리를 멈춰서 다시 켜야 하는 상태.
    private var needsRestart = false

    /// 게임을 띄우기 직전에 부른다. JVM 이 프로세스와 수명을 같이하므로 끄는 짝은 없다.
    func start() {
        queue.async { [self] in
            if !started { started = true; observe() }
            configure()
        }
    }

    /// 출력 설정이 바뀌었을 때 게임 중에 바로 반영한다.
    func apply() {
        queue.async { [self] in if started { configure() } }
    }

    /// 지금 어디로 나가는지 latestlog.txt 에 남긴다.
    func logRoute(_ why: String) {
        queue.async { [self] in log(why) }
    }

    // MARK: - 출력 경로

    /// 내장 스피커가 아닌 곳으로 나가고 있어서 돌려놓아야 하는지.
    static func needsSpeakerOverride(outputs: [AVAudioSession.Port], builtInOnly: Bool) -> Bool {
        builtInOnly && outputs.contains { $0 != .builtInSpeaker }
    }

    /// 다른 앱 소리와 **섞이게** 연다 — 섞이지 않는 세션은 다른 앱이 소리를 내면 끊긴다.
    @discardableResult
    private func configure() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            // playback 은 무음 모드를 따르지 않는다.
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            log("세션을 열지 못했습니다(\((error as NSError).code))")
            return false
        }
        if Self.needsSpeakerOverride(outputs: session.currentRoute.outputs.map(\.portType),
                                     builtInOnly: Self.builtInOnly) {
            // ⚠️ iOS 에서 이어폰을 제치고 스피커를 고르는 길은 playAndRecord 뿐이다
            //    (`overrideOutputAudioPort` 는 다른 카테고리에서 무시된다). 마이크는 열지 않는다.
            //    소리 특성이 playback 과 달라서 외부 기기가 있을 때만 쓴다.
            do {
                try session.setCategory(.playAndRecord, mode: .default,
                                        options: [.mixWithOthers, .defaultToSpeaker])
                try session.overrideOutputAudioPort(.speaker)
            } catch {
                log("내장 스피커로 돌리지 못했습니다(\((error as NSError).code))")
            }
        }
        log("출력 설정")
        return true
    }

    private func observe() {
        let center = NotificationCenter.default
        center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [self] note in
            let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt ?? 0
            // 기기를 꽂거나 뺀 경우만 본다. 우리가 일으킨 변화(categoryChange·override)에
            // 반응하면 끝없이 돈다.
            guard let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .newDeviceAvailable || reason == .oldDeviceUnavailable else { return }
            apply()
        }
        center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt ?? 0
            let began = AVAudioSession.InterruptionType(rawValue: raw) == .began
            queue.async { [self] in
                log(began ? "iOS 가 소리를 멈췄습니다" : "다른 소리가 끝났습니다")
                needsRestart = true
                // ⚠️ '끝남' 알림은 안 올 수 있다(위 3번 실측에서도 오지 않았다).
                //    그래서 기다리지 않고 직접 다시 켜 본다.
                queue.asyncAfter(deadline: .now() + 0.5) { [self] in restart(attemptsLeft: 5) }
            }
        }
        center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [self] _ in
            queue.async { [self] in needsRestart = true; restart(attemptsLeft: 5) }
        }
        // 백그라운드에서는 소리가 멈춘다. 돌아오면 다시 켠다.
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil) { [self] _ in
            queue.async { [self] in needsRestart = true }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [self] _ in
            queue.async { [self] in restart(attemptsLeft: 5) }
        }
    }

    // MARK: - 되살리기

    /// 통화처럼 우선순위가 높은 소리가 쥐고 있으면 실패한다. 몇 번만 더 해 보고, 그래도 안 되면
    /// '끝남' 알림이나 앱 복귀 때 다시 시도한다.
    private func restart(attemptsLeft: Int) {
        guard needsRestart, attemptsLeft > 0 else { return }
        DispatchQueue.main.async { [self] in
            // 앞에 있지 않을 때 켜면 iOS 가 거부한다 — didBecomeActive 가 다시 부른다.
            guard UIApplication.shared.applicationState == .active else { return }
            queue.async { [self] in
                guard needsRestart else { return }
                if configure() {
                    needsRestart = false
                    restartOpenAL()
                } else {
                    queue.asyncAfter(deadline: .now() + 1) { [self] in restart(attemptsLeft: attemptsLeft - 1) }
                }
            }
        }
    }

    /// 멈춘 RemoteIO 를 다시 돌린다. OpenAL 의 일시정지 확장(ALC_SOFT_pause_device)이 안에서
    /// AudioOutputUnitStop / Start 를 불러 준다 — 게임이 만든 소스·버퍼는 그대로다.
    private func restartOpenAL() {
        let path = Bundle.main.bundleURL.appending(path: "Frameworks/libopenal.dylib").path
        // 게임이 이미 올려 둔 것만 쓴다(NOLOAD) — 없으면 아직 소리를 낸 적이 없다.
        guard let lib = dlopen(path, RTLD_NOLOAD | RTLD_LAZY) else { return }
        defer { dlclose(lib) }
        typealias Current = @convention(c) () -> OpaquePointer?
        typealias DeviceOf = @convention(c) (OpaquePointer?) -> OpaquePointer?
        typealias Control = @convention(c) (OpaquePointer?) -> Void
        guard let current = dlsym(lib, "alcGetCurrentContext"),
              let deviceOf = dlsym(lib, "alcGetContextsDevice"),
              let pause = dlsym(lib, "alcDevicePauseSOFT"),
              let resume = dlsym(lib, "alcDeviceResumeSOFT"),
              let context = unsafeBitCast(current, to: Current.self)(),
              let device = unsafeBitCast(deviceOf, to: DeviceOf.self)(context) else { return }
        unsafeBitCast(pause, to: Control.self)(device)
        unsafeBitCast(resume, to: Control.self)(device)
        log("게임 소리를 다시 켰습니다")
    }

    private func log(_ message: String) {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs.map(\.portType.rawValue).joined(separator: ", ")
        print("[FlameAudio] \(message) — 출력: \(outputs.isEmpty ? "없음" : outputs), "
              + "방식: \(session.category.rawValue), 음량: \(Int(session.outputVolume * 100))%")
    }
}
