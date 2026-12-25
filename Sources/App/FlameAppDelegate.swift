import UIKit
import SwiftUI

/// UIKit 진입점. SwiftUI 화면은 `UIHostingController` 로 얹는다.
///
/// SwiftUI 의 `App` 라이프사이클을 쓰지 않는 이유는 `main.m` 머리말 참고 —
/// JLI 가 프로세스 진입점을 다시 호출하기 때문에, 진입점은 우리가 직접 쥐고 있어야 한다.
/// (PojavLauncher / Amethyst 도 같은 이유로 UIKit 구조다)
@objc(FlameAppDelegate)
final class FlameAppDelegate: UIResponder, UIApplicationDelegate {
    /// 앱 전체를 가로로 고정한다. 화면 버튼 배치가 전부 가로 기준이라
    /// 세로에서는 겹치고, 게임도 가로로만 띄운다.
    static var orientationMask: UIInterfaceOrientationMask = .landscape

    static let launcher = LauncherModel()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Task { @MainActor in
            await AuthStore.shared.restore()
            await Self.launcher.loadVersions()
        }
        return true
    }

    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        Self.orientationMask
    }
}

/// 창을 만드는 곳. Info.plist 의 `UIApplicationSceneManifest` 가 이 이름을 가리킨다.
///
/// ⚠️ 씬 방식은 **필수**다. iOS 27 SDK(Xcode 27)로 빌드하면 iOS 27 이 씬을 안 쓰는 앱을
///    띄우지 않고 끝낸다: "UIScene life cycle is required for apps built with this SDK."
///    그전에는 앱 델리게이트가 `UIWindow(frame: UIScreen.main.bounds)` 를 직접 만들었다.
@objc(FlameSceneDelegate)
final class FlameSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    /// 씬이 끊겼다 다시 붙어도 **같은 창**을 쓴다. 새로 만들면 돌고 있는 게임(JVM 은
    /// 프로세스당 하나)의 화면이 사라지고 런처 첫 화면으로 돌아가 버린다.
    private static var mainWindow: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        if let existing = Self.mainWindow {
            existing.windowScene = scene
            existing.makeKeyAndVisible()
            window = existing
            return
        }
        let root = RootView()
            .environment(FlameAppDelegate.launcher)
            .environment(AuthStore.shared)
            .preferredColorScheme(.dark)
            .tint(FlameColor.primary)

        let host = FlameHostingController(rootView: root)
        host.overrideUserInterfaceStyle = .dark
        host.view.backgroundColor = UIColor(FlameColor.bgDark)

        let window = FlameWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window
        Self.mainWindow = window
        OrientationLock.watch(window)
    }

    /// 씬 방식에서는 앱 델리게이트의 `application(_:open:)` 이 불리지 않는다 — URL 은 여기로 온다.
    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        guard contexts.contains(where: { $0.url.scheme == "flamelauncher" && $0.url.host == "jit-done" })
        else { return }
        // 폴링(최대 0.5초 간격)을 기다릴 필요가 없다 — 바로 확인하고 화면을 넘긴다.
        Task { @MainActor in JITStatus.shared.refresh() }
    }

    /// 앱이 앞으로 돌아올 때마다 방향을 다시 건다.
    func sceneDidBecomeActive(_ scene: UIScene) {
        OrientationLock.reassert()
        OrientationLock.attachToScene(window)
    }
}


/// 홈 인디케이터를 숨기는 호스팅 컨트롤러.
///
/// 인디케이터가 숨겨져 있으면 iOS 는 **먼저 한 번 쓸어야 인디케이터를 띄운다** —
/// 즉 바닥에서 시작하는 드래그(인벤토리 맨 아랫줄)가 한 단계 보호된다.
/// 예전에는 같은 목적으로 `preferredScreenEdgesDeferringSystemGestures` 를 켰는데,
/// 그건 인디케이터를 **계속 띄워 두는** 설정이라 오히려 역효과였다.
final class FlameHostingController<Content: View>: UIHostingController<Content> {
    // ⚠️ 가장자리 제스처 지연(`preferredScreenEdgesDeferringSystemGestures`)은 **걸지
    //    않는다**. 걸어 두면 iOS 가 "여기는 한 번 더 쓸어야 나갑니다" 를 알리려고 홈
    //    인디케이터를 계속 띄워 두기 때문에, 자동 숨김이 아예 오지 않는다 —
    //    `prefersHomeIndicatorAutoHidden` 과 정면으로 싸우는 설정이다.
    //    (SwiftUI 상속값이 0xa = left|right 라 아래에서 비운다. 자세한 사정은 GameView)
    override var prefersHomeIndicatorAutoHidden: Bool { true }

    // 앱 전체 가로 고정 — 뿌리 컨트롤러도 스스로 가로만 답한다(마스크·Info.plist 와 같은 값).
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }
    override var preferredInterfaceOrientationForPresentation: UIInterfaceOrientation { .landscapeRight }

    // ⚠️ 상속하면 `.left | .right`(0xa) 가 나온다 — SwiftUI 기본값이다.
    //    하나라도 지연하면 인디케이터가 안 사라지므로 비운다(GameView 주석 참고).
    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { [] }

    // 자식(SwiftUI 콘텐츠)에게 위임되면 위 값들이 무시된다. 우리가 답한다.
    override var childForHomeIndicatorAutoHidden: UIViewController? { nil }
    override var childForScreenEdgesDeferringSystemGestures: UIViewController? { nil }
}
