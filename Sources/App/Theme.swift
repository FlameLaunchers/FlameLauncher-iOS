import SwiftUI

/// 색. 글자색은 마인크래프트 채팅 색(노랑·초록·빨강·하늘)에서 고른 순색이다 — 픽셀 글꼴은
/// 획이 가늘어서 채도가 낮으면 어두운 판 위에서 안 읽힌다.
///
/// 상자·버튼의 색은 여기가 아니라 `PixelBox` 가 갖는다. 안드로이드 `Color.kt` 와 같은 값이다.
enum FlameColor {
    static let textMain     = hex(0xFFFFFF)
    static let textSub      = hex(0xB4B4B4)
    static let primary      = hex(0xFFFF55)   // 강조 글자·값
    static let light        = hex(0xFFFFA0)   // 눌린 버튼 글자
    static let accent       = hex(0x55FFFF)
    static let green        = hex(0x55FF55)
    static let red          = hex(0xFF6B6B)
    static let orange       = hex(0xFFAA00)

    static let bgDark       = hex(0x15100C)   // 화면이 그려지기 전 바탕
    static let bgSurface    = hex(0x1E1E1E)   // 시스템 화면(사파리)의 막대
    static let bgBorder     = hex(0x5C5C5C)   // 구분선

    static let tagRelease   = hex(0x55FF55)
    static let tagSnapshot  = hex(0xFF9CFF)
    static let tagOld       = hex(0xA0A0A0)

    static func hex(_ rgb: UInt32, alpha: Double = 1) -> Color {
        Color(
            .sRGB,
            red:   Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue:  Double(rgb & 0xFF) / 255,
            opacity: alpha
        )
    }
}

// MARK: - 반응형 크기

/// Compose 쪽 `WindowSizeUtil` 대응. 안드로이드는 smallestScreenWidthDp 로 갈랐지만
/// iOS 에는 폴더블이 없으므로 idiom + 가로폭으로 충분하다.
enum Sizing {
    static var isTablet: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// iPhone SE / mini 처럼 좁은 화면. Compose 의 `isCompact()`(sw < 360dp) 대응.
    static var isCompact: Bool {
        !isTablet && UIScreen.main.bounds.width < 380
    }

    /// tablet / compact / 일반 폰 세 갈래로 값을 고르는 헬퍼.
    /// Compose 코드가 `if (tablet) 14.sp else if (compact) 10.sp else 12.sp` 를
    /// 도배하고 있어서, 그 패턴을 한 줄로 줄인다.
    static func pick<T>(_ tablet: T, _ phone: T, _ compact: T) -> T {
        if isTablet { return tablet }
        return isCompact ? compact : phone
    }
}
