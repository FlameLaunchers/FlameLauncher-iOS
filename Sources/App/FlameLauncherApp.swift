import SwiftUI

// 진입점은 `Sources/Natives/main.m` + `FlameAppDelegate` 다.
// SwiftUI 의 `@main` 을 쓰지 않는 이유는 main.m 머리말 참고
// (JLI 가 프로세스 진입점을 다시 호출한다).

/// 안드로이드는 화면마다 Activity 였지만(MainActivity / SettingsActivity / ...),
/// iOS 는 NavigationStack 하나로 충분하다 — Intent·결과 콜백·백스택 관리가 통째로 사라진다.
struct RootView: View {
    @Environment(LauncherModel.self) private var launcher

    var body: some View {
        @Bindable var launcher = launcher

        NavigationStack(path: $launcher.path) {
            MainView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .settings:
                        SettingsView()
                    case .instanceSettings(let id):
                        InstanceSettingsView(instanceId: id)
                    case .contentBrowser:
                        ContentBrowserView()
                    case .terracotta:
                        TerracottaView()
                    case .contentDetail(let item):
                        ContentDetailView(item: item)
                    case .keyLayout:
                        KeyLayoutEditorView()
                    case .crashReport(let id):
                        CrashReportView(instanceId: id)
                    }
                }
        }
        // ⚠️ 앱의 알림은 **이 하나로만** 띄운다(LauncherModel.AlertMessage 참고).
        .pixelDialog(
            Text(launcher.alert?.title ?? ""),
            isPresented: Binding(get: { launcher.alert != nil }, set: { if !$0 { launcher.alert = nil } }),
            message: Text(launcher.alert?.message ?? ""),
            buttons: alertButtons
        )
        .fullScreenCover(item: $launcher.runningInstance) { meta in
                // ⚠️ 시트/커버는 SwiftUI 가 **별도의 PresentationHostingController** 로 띄운다.
                //    우리는 환경을 루트 UIHostingController 바깥에서 걸기 때문에(AppDelegate),
                //    iOS 는 알아서 복사해 주지만 맥('Designed for iPad')은 안 해준다 —
                //    그쪽에서 @Environment(LauncherModel.self) 를 읽는 순간
                //    "No Observable object of type LauncherModel found" 로 죽는다.
                //    모달 경계에서는 직접 넣어준다.
            GameView(meta: meta)
                .environment(launcher)
                .environment(AuthStore.shared)
        }
        // ⚠️ JIT 은 여기서 미리 켜지 않는다. 켜려면 StikDebug(세로 앱)로 넘어갔다 와야 해서,
        //    런처를 열기만 해도 화면이 세로로 바뀌었다(실측 약 4초). 게다가 게임을 바로 띄우지
        //    않으면 그 사이 디버거가 떨어져 한 번 더 넘어갔다. 실행할 때 게임 화면이 켠다.
        .task {
            // 페어링 파일부터 챙긴다 — 밖에서 들어온 걸 거두고, 없으면 키체인에서 되살린다.
            // (JIT 경로가 그 파일을 쓰므로 실행보다 **먼저**여야 한다)
            PairingFile.restoreIfNeeded()
            launcher.resumePendingLaunchIfNeeded()
        }
    }

    private var alertButtons: [PixelDialogButton] {
        guard let alert = launcher.alert, let confirm = alert.confirm else {
            return [PixelDialogButton(title: "확인")]
        }
        return [
            PixelDialogButton(title: LocalizedStringKey(alert.cancelTitle)),
            PixelDialogButton(title: LocalizedStringKey(alert.confirmTitle ?? "확인"), role: .primary, action: confirm),
        ]
    }
}

enum Route: Hashable {
    case settings
    case instanceSettings(String)
    case contentBrowser
    case contentDetail(ContentItem)
    case keyLayout
    case terracotta
    case crashReport(String)
}
