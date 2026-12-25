import SwiftUI

/// 가상 키패드 편집기. 안드로이드 `KeyboardLayoutEditorScreen` 이식.
///
/// 버튼을 끌어서 옮기고, 선택한 버튼은 크기를 조절하거나 지울 수 있다.
/// 좌표는 화면 비율(0~1)로 저장하므로 기기가 바뀌어도 배치가 유지된다.
///
/// ⚠️ 버튼 크기 공식(`KeyMetrics`)은 실제 게임 화면과 **공유해야** 한다.
///    두 화면의 크기 계산이 어긋나면 편집한 결과가 게임에서 다르게 보인다.
struct KeyLayoutEditorView: View {
    @State private var layout = KeyLayoutStore.load()
    @State private var selectedId: String?
    @State private var showAddSheet = false
    @State private var saved = false
    @State private var confirmReset = false

    private var selected: KeyButton? { layout.first { $0.id == selectedId } }

    var body: some View {
        PixelScreen(String(localized: "키 배치 편집")) {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.25)
                    .contentShape(Rectangle())
                    .onTapGesture { selectedId = nil }

                Text("버튼을 끌어서 배치하세요")
                    .font(.flame(size: 11))
                    .foregroundStyle(FlameColor.textSub.opacity(0.6))
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)

                ForEach(layout) { button in
                    DraggableKey(
                        button: button,
                        canvas: geo.size,
                        selected: selectedId == button.id,
                        onSelect: { selectedId = button.id },
                        onMove: { move(button.id, to: $0, in: geo.size) }
                    )
                }

                // 고른 버튼을 가리지 않게 반대쪽 위에 띄운다.
                if let selected {
                    inspector(selected).padding(12)
                        .frame(maxWidth: .infinity, alignment: selected.x < 0.5 ? .trailing : .leading)
                }
            }
        }
        } trailing: {
            if saved {
                PixelLabel("배치를 저장했어요", icon: .check)
                    .font(.flame(size: 12)).foregroundStyle(FlameColor.green)
            } else {
                PixelIconButton(icon: .recycle, label: "기본값으로 되돌리기") { confirmReset = true }
                PixelIconButton(icon: .plus, label: "키 추가") { showAddSheet = true }
                Button("저장") {
                    KeyLayoutStore.save(layout)
                    flashSaved()
                }
                .buttonStyle(PixelButtonStyle(height: 36, expand: false))
            }
        }
        .pixelDialog(
            Text("기본값으로 되돌리기"), isPresented: $confirmReset,
            message: Text("지금 배치가 지워지고 처음 배치로 돌아갑니다."),
            buttons: [
                PixelDialogButton(title: "취소"),
                PixelDialogButton(title: "되돌리기", role: .danger) {
                    layout = KeyLayoutStore.reset()
                    selectedId = nil
                },
            ]
        )
        .sheet(isPresented: $showAddSheet) {
            AddKeySheet { info in
                showAddSheet = false
                add(info)
            }
        }
    }

    // MARK: - 선택된 버튼 조작

    private func inspector(_ button: KeyButton) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "\(button.displayName) 편집"))
                .font(.flame(size: 13, weight: .bold))
                .foregroundStyle(FlameColor.textMain)

            HStack(spacing: 8) {
                stepper(String(localized: "가로"), value: button.width) { resize(button.id, dw: $0, dh: 0) }
                stepper(String(localized: "세로"), value: button.height) { resize(button.id, dw: 0, dh: $0) }
            }

            HStack(spacing: 8) {
                Button(button.isAccent ? "강조 해제" : "강조") { toggleAccent(button.id) }
                    .buttonStyle(PixelButtonStyle(role: .stone, height: 34))
                Button("삭제") {
                    layout.removeAll { $0.id == button.id }
                    selectedId = nil
                }
                .buttonStyle(PixelButtonStyle(role: .danger, height: 34))
            }
        }
        .padding(12)
        .frame(width: 300)
        .pixelBox(.panel)
        .background(FlameColor.bgDark)
    }

    private func stepper(_ title: String, value: Double,
                         onChange: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(title).font(.flame(size: 11)).foregroundStyle(FlameColor.textSub).lineLimit(1).fixedSize()
            PixelIconButton(icon: .minus, label: "줄이기", side: 30) { onChange(-8) }
            Text("\(Int(value))")
                .font(.flame(size: 11, design: .monospaced))
                .foregroundStyle(FlameColor.textMain)
                .frame(width: 26)
            PixelIconButton(icon: .plus, label: "키우기", side: 30) { onChange(8) }
        }
    }

    // MARK: - 편집

    private func move(_ id: String, to point: CGPoint, in canvas: CGSize) {
        guard let index = layout.firstIndex(where: { $0.id == id }) else { return }
        layout[index].x = min(max(point.x / canvas.width, 0.03), 0.97)
        layout[index].y = min(max(point.y / canvas.height, 0.03), 0.97)
    }

    private func resize(_ id: String, dw: Double, dh: Double) {
        guard let index = layout.firstIndex(where: { $0.id == id }) else { return }
        // 접근성 최소 터치 타깃 아래로는 못 내려가게 막는다.
        layout[index].width = min(max(layout[index].width + dw, 36), 140)
        layout[index].height = min(max(layout[index].height + dh, 36), 140)
    }

    private func toggleAccent(_ id: String) {
        guard let index = layout.firstIndex(where: { $0.id == id }) else { return }
        layout[index].isAccent.toggle()
    }

    private func add(_ info: GlfwKeyCatalog.KeyInfo) {
        // 같은 키를 두 번 올리면 하나는 영원히 가려진다 — id 에 순번을 붙여 구분한다.
        let base = "k\(info.code)"
        var id = base
        var suffix = 1
        while layout.contains(where: { $0.id == id }) {
            suffix += 1
            id = "\(base)_\(suffix)"
        }
        layout.append(KeyButton(id: id, label: info.label, glfwCode: info.code, x: 0.5, y: 0.5))
        selectedId = id
    }

    private func flashSaved() {
        withAnimation { saved = true }
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation { saved = false }
        }
    }
}

private struct DraggableKey: View {
    let button: KeyButton
    let canvas: CGSize
    let selected: Bool
    let onSelect: () -> Void
    let onMove: (CGPoint) -> Void

    @State private var dragOffset: CGSize = .zero

    var body: some View {
        let rect = KeyMetrics.rect(for: button, in: canvas)

        PixelKey(button: button, size: rect.size)
            .overlay { if selected { Rectangle().strokeBorder(FlameColor.primary, lineWidth: 2) } }
            .position(x: rect.midX + dragOffset.width, y: rect.midY + dragOffset.height)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        onSelect()
                        dragOffset = value.translation
                    }
                    .onEnded { value in
                        onMove(CGPoint(x: rect.midX + value.translation.width,
                                       y: rect.midY + value.translation.height))
                        dragOffset = .zero
                    }
            )
    }
}

private struct AddKeySheet: View {
    let onAdd: (GlfwKeyCatalog.KeyInfo) -> Void

    var body: some View {
        PixelScreen(String(localized: "키 추가"), closes: true) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(GlfwKeyCatalog.grouped, id: \.0) { group, keys in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(group)
                                    .font(.flame(size: 12, weight: .bold))
                                    .foregroundStyle(FlameColor.textSub)
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5),
                                          spacing: 8) {
                                    ForEach(keys) { key in
                                        Button { onAdd(key) } label: {
                                            Text(key.label)
                                                .font(.flame(size: 12, weight: .bold))
                                                .foregroundStyle(FlameColor.textMain)
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.6)
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 12)
                                                .pixelBox(.stone(selected: false))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
        }
        .presentationCornerRadius(0)
    }
}
