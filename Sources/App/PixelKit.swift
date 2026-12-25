import SwiftUI

// 마인크래프트풍 픽셀 UI 부품.
//
// ⚠️ 텍스처·글꼴·소리 같은 **마인크래프트 자산은 하나도 쓰지 않는다**(저작권). 돌 버튼의 결,
//    흙 배경, 아이콘까지 전부 여기서 그린다. 글꼴은 Galmuri(SIL OFL 1.1 — NOTICE 참고).
//
// 화면은 이 부품만으로 만든다. 색·테두리를 화면마다 직접 그리면 다시 제각각이 된다.

// MARK: - 글꼴

extension Font {
    /// 픽셀 글꼴. `.system(size:weight:design:)` 자리에 그대로 쓴다.
    ///
    /// ⚠️ 픽셀 글꼴은 **아무 크기로나 그리면 뭉개진다.** 글꼴 한 칸이 화면 픽셀의 정수배가 되는
    ///    크기로만 맞춘다(Galmuri9 = 10칸, Galmuri11 = 12칸).
    static func flame(size: CGFloat, weight: Weight = .regular, design: Design = .default) -> Font {
        let face = PixelFont.face(size: size, bold: [.bold, .heavy, .black, .semibold].contains(weight),
                                  scale: UIScreen.main.scale)
        return .custom(face.name, fixedSize: face.size)
    }
}

enum PixelFont {
    static func face(size: CGFloat, bold: Bool, scale: CGFloat) -> (name: String, size: CGFloat) {
        // 10pt 이하는 작은 글꼴(굵은 게 없다). 나머지는 12칸 글꼴을 정수배로.
        let small = size <= 10.5
        let grid: CGFloat = small ? 10 : 12
        // 14·15 는 12 로 내린다 — 16 으로 올리면 한 줄에 들어가던 이름이 잘린다. 구분은 굵기가 한다.
        let wanted = small ? 10 : (size <= 15 ? 12 : size)
        let dots = max(1, (wanted * scale / grid).rounded())
        return (small ? "Galmuri9-Regular" : bold ? "Galmuri11-Bold" : "Galmuri11-Regular", grid * dots / scale)
    }
}

extension View {
    /// 글자 오른쪽 아래에 딱딱한 그림자 한 칸.
    func pixelShadow() -> some View { shadow(color: .black.opacity(0.75), radius: 0, x: 1, y: 1) }
}

// MARK: - 상자

/// 각진 테두리 + 밝은 위·왼쪽 / 어두운 아래·오른쪽. 버튼·패널·입력칸이 모두 이 하나다.
struct PixelBox: View {
    enum Kind: Equatable {
        case panel                       // 어두운 반투명 판
        case slot                        // 움푹 들어간 칸(입력·목록 안쪽)
        case row(selected: Bool)         // 목록 한 줄
        case stone(selected: Bool)       // 돌 버튼
        case disabled
        case grass                       // 가장 중요한 버튼(실행)
        case danger                      // 되돌릴 수 없는 일
        case notice                      // 경고 문구 판
        case key(pressed: Bool, accent: Bool)   // 게임 위 반투명 버튼
    }

    var kind: Kind
    /// 테두리 한 칸.
    static let unit: CGFloat = 2

    private struct Look {
        var fill: Color
        var outline: Color
        var light: Color
        var shade: Color
        var grain = 0.0
    }

    private var look: Look {
        func c(_ v: UInt32, _ a: Double = 1) -> Color { FlameColor.hex(v, alpha: a) }
        switch kind {
        case .panel:                return Look(fill: c(0x161616, 0.80), outline: c(0x000000), light: c(0x565656), shade: c(0x303030))
        case .slot:                 return Look(fill: c(0x000000, 0.55), outline: c(0x5C5C5C), light: c(0x000000, 0.6), shade: c(0x2A2A2A))
        case .row(false):           return Look(fill: c(0x000000, 0.42), outline: c(0x000000, 0.42), light: .clear, shade: .clear)
        case .row(true):            return Look(fill: c(0x26305C, 0.88), outline: c(0xFFFFFF), light: c(0x5E6DB8), shade: c(0x141A36))
        case .stone(false):         return Look(fill: c(0x6C6C6C), outline: c(0x000000), light: c(0xA8A8A8), shade: c(0x484848), grain: 1)
        case .stone(true):          return Look(fill: c(0x6470AE), outline: c(0xFFFFFF), light: c(0xA5B0EA), shade: c(0x3C4678), grain: 1)
        case .disabled:             return Look(fill: c(0x2B2B2B), outline: c(0x000000), light: c(0x363636), shade: c(0x222222), grain: 0.5)
        case .grass:                return Look(fill: c(0x458E2C), outline: c(0x000000), light: c(0x82CC5F), shade: c(0x2A5C19), grain: 1)
        case .danger:               return Look(fill: c(0x92332D), outline: c(0x000000), light: c(0xD0695F), shade: c(0x5C1B17), grain: 1)
        case .notice:               return Look(fill: c(0x3A1210, 0.88), outline: c(0x000000), light: c(0x8E3A33), shade: c(0x5C1B17))
        case .key(false, false):    return Look(fill: c(0x3C3C3C, 0.52), outline: c(0x000000, 0.75), light: c(0xDADADA, 0.50), shade: c(0x000000, 0.42))
        case .key(false, true):     return Look(fill: c(0x7A3A22, 0.62), outline: c(0x000000, 0.75), light: c(0xFFC08A, 0.60), shade: c(0x000000, 0.45))
        case .key(true, _):         return Look(fill: c(0x6470AE, 0.80), outline: c(0xFFFFFF, 0.95), light: c(0x2A3258, 0.60), shade: c(0xA5B0EA, 0.70))
        }
    }

    var body: some View {
        let look = look
        Canvas { context, size in
            let u = Self.unit, w = size.width, h = size.height
            // 반투명 색이 겹쳐 진해지지 않게 조각끼리 겹치지 않는다.
            func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color) {
                guard width > 0, height > 0 else { return }
                context.fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(color))
            }
            bar(0, 0, w, u, look.outline); bar(0, h - u, w, u, look.outline)
            bar(0, u, u, h - 2 * u, look.outline); bar(w - u, u, u, h - 2 * u, look.outline)
            bar(u, u, w - 2 * u, u, look.light); bar(u, 2 * u, u, h - 4 * u, look.light)
            bar(u, h - 2 * u, w - 2 * u, u, look.shade); bar(w - 2 * u, 2 * u, u, h - 4 * u, look.shade)
            let inner = CGRect(x: 2 * u, y: 2 * u, width: max(0, w - 4 * u), height: max(0, h - 4 * u))
            context.fill(Path(inner), with: .color(look.fill))
            if look.grain > 0 {
                context.opacity = look.grain
                context.fill(Path(inner), with: .tiledImage(PixelTexture.grain))
            }
        }
    }
}

extension View {
    func pixelBox(_ kind: PixelBox.Kind) -> some View { background(PixelBox(kind: kind)) }

    /// 버튼 **바깥**에 붙인 여백·상자까지 눌리게 한다.
    ///
    /// ⚠️ SwiftUI 의 Button 은 **라벨 모양**으로만 히트 테스트한다. 상자처럼 보이는 것은
    ///    상자 전체가 눌려야 한다("이 인스턴스 삭제" 가 글자 양옆에서 안 눌린 적이 있다).
    func flameTappable() -> some View { contentShape(Rectangle()) }
}

// MARK: - 직접 그리는 바탕

enum PixelTexture {
    /// 돌 버튼의 결. 회색 위에 얹는 옅은 얼룩.
    static let grain = Image(uiImage: noise(side: 16, dot: 2) { value in
        value < 0.30 ? UIColor(white: 0, alpha: 0.10)
            : value > 0.72 ? UIColor(white: 1, alpha: 0.07) : .clear
    })

    /// 메뉴 뒤에 까는 어두운 흙.
    static let dirt = Image(uiImage: noise(side: 32, dot: 4) { value in
        let tones: [UInt32] = [0x2A1D14, 0x33241A, 0x3B2A1E, 0x453224, 0x3B2A1E, 0x33241A, 0x38322D]
        return UIColor(FlameColor.hex(tones[min(tones.count - 1, Int(value * Double(tones.count)))]))
    })

    /// 매번 같은 무늬가 나오도록 고정된 수열을 쓴다(타일끼리 이어져야 한다).
    private static func noise(side: Int, dot: CGFloat, color: (Double) -> UIColor) -> UIImage {
        // (SplitMix64 — 값이 이웃끼리 닮으면 줄무늬가 보인다. xorshift32 가 그랬다)
        var state: UInt64 = 0x9E3779B97F4A7C15
        let length = CGFloat(side) * dot
        return UIGraphicsImageRenderer(size: CGSize(width: length, height: length)).image { context in
            for y in 0..<side {
                for x in 0..<side {
                    state &+= 0x9E3779B97F4A7C15
                    var mixed = state
                    mixed = (mixed ^ (mixed >> 30)) &* 0xBF58476D1CE4E5B9
                    mixed = (mixed ^ (mixed >> 27)) &* 0x94D049BB133111EB
                    mixed ^= mixed >> 31
                    color(Double(mixed % 1000) / 1000).setFill()
                    context.fill(CGRect(x: CGFloat(x) * dot, y: CGFloat(y) * dot, width: dot, height: dot))
                }
            }
        }
    }
}

/// 모든 화면의 바탕.
struct PixelBackground: View {
    var body: some View {
        Rectangle().fill(.image(PixelTexture.dirt))
            .overlay(LinearGradient(colors: [.black.opacity(0.10), .black.opacity(0.45)],
                                    startPoint: .top, endPoint: .bottom))
            .ignoresSafeArea()
    }
}

/// 원래 그림을 거친 픽셀로 바꿔 보여준다(로고).
struct PixelatedImage: View {
    let name: String
    let size: CGFloat
    var dots = 18

    private static var cache: [String: UIImage] = [:]

    var body: some View {
        Image(uiImage: small).interpolation(.none).resizable().scaledToFit()
            .frame(width: size, height: size)
    }

    private var small: UIImage {
        let key = "\(name)-\(dots)"
        if let hit = Self.cache[key] { return hit }
        guard let source = UIImage(named: name) else { return UIImage() }
        let ratio = min(CGFloat(dots) / source.size.width, CGFloat(dots) / source.size.height)
        let target = CGSize(width: (source.size.width * ratio).rounded(),
                            height: (source.size.height * ratio).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let made = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            source.draw(in: CGRect(origin: .zero, size: target))
        }
        Self.cache[key] = made
        return made
    }
}

// MARK: - 버튼

struct PixelButtonStyle: ButtonStyle {
    enum Role { case primary, stone, danger }

    var role: Role = .primary
    var height: CGFloat = 44
    /// 가로를 꽉 채울지. 끄면 글자 폭 + 여백.
    var expand = true
    var inset: CGFloat = 12
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.flame(size: 13, weight: .bold))
            .foregroundStyle(!isEnabled ? FlameColor.textSub.opacity(0.7)
                             : configuration.isPressed ? FlameColor.light : .white)
            .pixelShadow()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, inset)
            .frame(maxWidth: expand ? .infinity : nil)
            .frame(height: height)
            .pixelBox(box(pressed: configuration.isPressed))
            .flameTappable()
    }

    private func box(pressed: Bool) -> PixelBox.Kind {
        guard isEnabled else { return .disabled }
        if pressed { return .stone(selected: true) }
        switch role {
        case .primary: return .grass
        case .stone:   return .stone(selected: false)
        case .danger:  return .danger
        }
    }
}

/// 아이콘 하나짜리 돌 버튼.
struct PixelIconButton: View {
    let icon: PixelIcon
    let label: LocalizedStringKey
    var side: CGFloat = 36
    var role: PixelButtonStyle.Role = .stone
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            icon.view(side * 0.5).frame(width: side)
        }
        .buttonStyle(PixelButtonStyle(role: role, height: side, expand: false, inset: 0))
        .accessibilityLabel(Text(label))
    }
}

/// 아이콘 + 글자.
struct PixelLabel<Title: View>: View {
    let icon: PixelIcon
    var size: CGFloat = 14
    @ViewBuilder let title: Title

    var body: some View {
        HStack(spacing: 6) { icon.view(size); title }
    }
}

extension PixelLabel where Title == Text {
    init(_ title: LocalizedStringKey, icon: PixelIcon, size: CGFloat = 14) {
        self.init(icon: icon, size: size) { Text(title) }
    }
    init(verbatim title: String, icon: PixelIcon, size: CGFloat = 14) {
        self.init(icon: icon, size: size) { Text(verbatim: title) }
    }
}

// MARK: - 조작부

/// 네모난 켜기/끄기.
struct PixelToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 10) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    PixelBox(kind: configuration.isOn ? .grass : .disabled)
                    PixelBox(kind: .stone(selected: false)).frame(width: 24)
                }
                .frame(width: 50, height: 26)
            }
            .flameTappable()
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// 돌 손잡이가 달린 슬라이더.
struct PixelSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    private static let knob: CGFloat = 16

    init(value: Binding<Double>, in range: ClosedRange<Double>, step: Double) {
        _value = value
        self.range = range
        self.step = step
    }

    var body: some View {
        GeometryReader { geo in
            let travel = max(1, geo.size.width - Self.knob)
            ZStack(alignment: .leading) {
                PixelBox(kind: .slot).frame(height: 20)
                PixelBox(kind: .stone(selected: false))
                    .frame(width: Self.knob, height: 28)
                    .offset(x: travel * Self.fraction(value, in: range))
            }
            .frame(maxHeight: .infinity)
            .overlay(HorizontalDragArea { x in set((x - Self.knob / 2) / travel) })
        }
        .frame(height: 34)
        .accessibilityRepresentation { Slider(value: $value, in: range, step: step) }
    }

    private func set(_ fraction: Double) {
        let next = Self.snapped(fraction, in: range, step: step)
        if next != value { value = next }
    }

    static func fraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        guard range.upperBound > range.lowerBound else { return 0 }
        return min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    /// 손가락 위치(0~1) → 단계에 맞춘 값. 범위 끝은 단계에 안 떨어져도 닿을 수 있어야 한다.
    static func snapped(_ fraction: Double, in range: ClosedRange<Double>, step: Double) -> Double {
        if fraction >= 1 { return range.upperBound }
        let raw = min(max(fraction, 0), 1) * (range.upperBound - range.lowerBound)
        return min(range.lowerBound + (raw / step).rounded() * step, range.upperBound)
    }
}

/// 가로 끌기와 누르기만 받는 투명한 판. 세로로 밀면 바깥 스크롤이 가져간다.
///
/// ⚠️ SwiftUI `DragGesture` 로는 안 된다 — `simultaneousGesture` 로 걸어도 슬라이더 위에서 시작한
///    세로 밀기에 화면이 꼼짝하지 않았다(iOS 27 실측). 가로 화면은 짧아서 늘 걸린다.
private struct HorizontalDragArea: UIViewRepresentable {
    let onMove: (CGFloat) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.moved))
        pan.delegate = context.coordinator
        view.addGestureRecognizer(pan)
        view.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.moved)))
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { context.coordinator.onMove = onMove }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var onMove: (CGFloat) -> Void = { _ in }

        @objc func moved(_ gesture: UIGestureRecognizer) { onMove(gesture.location(in: gesture.view).x) }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer else { return true }
            let speed = pan.velocity(in: pan.view)
            return abs(speed.x) > abs(speed.y)
        }
    }
}

/// 도는 네모 여덟 칸.
struct PixelSpinner: View {
    var size: CGFloat = 24
    private static let ring = [(0, 0), (1, 0), (2, 0), (2, 1), (2, 2), (1, 2), (0, 2), (0, 1)]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.11)) { timeline in
            let head = Int(timeline.date.timeIntervalSinceReferenceDate / 0.11) % 8
            Canvas { context, canvas in
                let cell = canvas.width / 3
                for (index, spot) in Self.ring.enumerated() {
                    let age = (head - index + 8) % 8
                    let rect = CGRect(x: CGFloat(spot.0) * cell + cell * 0.1, y: CGFloat(spot.1) * cell + cell * 0.1,
                                      width: cell * 0.8, height: cell * 0.8)
                    context.fill(Path(rect), with: .color(age == 0 ? .white : FlameColor.green.opacity(max(0.15, 1 - Double(age) * 0.16))))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(Text("불러오는 중"))
    }
}

/// 경험치 막대처럼 칸이 나뉜 진행 막대.
struct PixelProgressBar: View {
    let fraction: Double

    var body: some View {
        Canvas { context, size in
            let u: CGFloat = 1
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            let inner = CGRect(x: u, y: u, width: size.width - 2 * u, height: size.height - 2 * u)
            context.fill(Path(inner), with: .color(FlameColor.hex(0x2E3A24)))
            var filled = inner
            filled.size.width = inner.width * min(max(fraction, 0), 1)
            context.fill(Path(filled), with: .color(FlameColor.hex(0x6BC23D)))
            filled.size.height = 2
            context.fill(Path(filled), with: .color(FlameColor.hex(0xB6F08A)))
            for index in 1..<18 {
                let x = (inner.minX + inner.width * CGFloat(index) / 18).rounded()
                context.fill(Path(CGRect(x: x, y: u, width: u, height: inner.height)), with: .color(.black.opacity(0.55)))
            }
        }
        .frame(height: 8)
    }
}

/// 작은 이름표(정식·추천 등).
struct PixelTag: View {
    let text: Text
    let color: Color
    var body: some View {
        text.font(.flame(size: 10)).foregroundStyle(color)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(color.opacity(0.18))
            .overlay(Rectangle().strokeBorder(color.opacity(0.55), lineWidth: 1))
            .lineLimit(1).fixedSize()
    }
}

// MARK: - 화면 틀

/// 제목 줄 + 본문. 시스템 내비게이션 바 대신 쓴다 — iOS 26 의 유리 버튼은 이 화면들과 어울리지 않는다.
struct PixelScreen<Content: View, Trailing: View>: View {
    private let title: String
    private let closes: Bool
    private let onBack: (() -> Void)?
    private let content: Content
    private let trailing: Trailing
    @Environment(\.dismiss) private var dismiss

    /// - closes: 뒤로 가는 화면이 아니라 닫는 시트.
    /// - onBack: 닫는 대신 할 일(시트 안에서 한 단계 뒤로).
    init(_ title: String, closes: Bool = false, onBack: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.closes = closes
        self.onBack = onBack
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.flame(size: 16, weight: .bold)).foregroundStyle(FlameColor.textMain).pixelShadow()
                    .lineLimit(1)
                    .padding(.horizontal, 130)   // 양옆 버튼과 겹치지 않게
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 8) {
                    PixelIconButton(icon: closes ? .cross : .back, label: closes ? "닫기" : "뒤로", action: back)
                    Spacer()
                    trailing
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(PixelBar(edge: .bottom).ignoresSafeArea(edges: [.top, .horizontal]))

            content.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(PixelBackground())
        .toolbar(.hidden, for: .navigationBar)
        .modifier(EdgeSwipeBack(enabled: !closes, action: back))
    }

    private func back() { if let onBack { onBack() } else { dismiss() } }
}

extension PixelScreen where Trailing == EmptyView {
    init(_ title: String, closes: Bool = false, onBack: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title, closes: closes, onBack: onBack, content: content, trailing: { EmptyView() })
    }
}

/// 내비게이션 바를 숨기면 iOS 의 "왼쪽 끝에서 밀어 뒤로" 도 꺼진다 — 그 동작을 되살린다.
private struct EdgeSwipeBack: ViewModifier {
    let enabled: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .global).onEnded { drag in
                if drag.startLocation.x < 30, drag.translation.width > 70,
                   abs(drag.translation.height) < 60 { action() }
            },
            including: enabled ? .all : .subviews
        )
    }
}

/// 위·아래 띠의 바탕. 경계는 어두운 줄 + 밝은 줄.
struct PixelBar: View {
    let edge: VerticalEdge

    var body: some View {
        Rectangle().fill(.black.opacity(0.55))
            .overlay(alignment: edge == .bottom ? .bottom : .top) {
                VStack(spacing: 0) {
                    Rectangle().fill(edge == .bottom ? FlameColor.bgBorder : .black).frame(height: 2)
                    Rectangle().fill(edge == .bottom ? .black : FlameColor.bgBorder).frame(height: 2)
                }
            }
    }
}

// MARK: - 대화상자

struct PixelDialogButton {
    let title: LocalizedStringKey
    var role: PixelButtonStyle.Role = .stone
    var action: () -> Void = {}
}

private struct PixelDialog: View {
    let title: Text
    let message: Text
    let buttons: [PixelDialogButton]
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                title.font(.flame(size: 16, weight: .bold)).foregroundStyle(FlameColor.primary).pixelShadow()
                    .multilineTextAlignment(.center)
                ViewThatFits(in: .vertical) {
                    body(message)
                    ScrollView { body(message) }
                }
                HStack(spacing: 10) {
                    ForEach(buttons.indices, id: \.self) { index in
                        Button(buttons[index].title) {
                            close()
                            buttons[index].action()
                        }
                        .buttonStyle(PixelButtonStyle(role: buttons[index].role, height: 42))
                    }
                }
            }
            .padding(20)
            .pixelBox(.panel)
            .background(PixelBackground().clipped())
            .frame(maxWidth: 440)
            .padding(16)
            .accessibilityAddTraits(.isModal)
        }
    }

    private func body(_ message: Text) -> some View {
        message.font(.flame(size: 12)).foregroundStyle(FlameColor.textMain).lineSpacing(3)
            .multilineTextAlignment(.center).frame(maxWidth: .infinity)
    }
}

extension View {
    /// 시스템 알림 대신 쓰는 대화상자. 화면 전체(`PixelScreen`)에 붙인다.
    func pixelDialog(_ title: Text, isPresented: Binding<Bool>, message: Text,
                     buttons: [PixelDialogButton]) -> some View {
        overlay {
            if isPresented.wrappedValue {
                PixelDialog(title: title, message: message, buttons: buttons) { isPresented.wrappedValue = false }
            }
        }
    }
}
