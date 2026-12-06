import SwiftUI

struct PlayControlsOverlay: View {
    let input: PlayInput
    var playerName: String

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                HStack(alignment: .bottom, spacing: 0) {
                    Thumbstick(input: input)
                        .frame(width: geo.size.width * 0.45, height: min(geo.size.height * 0.6, 320))
                    Spacer(minLength: 0)
                    JumpButton(input: input)
                        .padding(.trailing, 34)
                        .padding(.bottom, 38)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            .overlay(alignment: .topLeading) {
                HStack(spacing: 8) {
                    Image(systemName: "person.fill")
                    Text(playerName).font(.studio(13, .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(.black.opacity(0.45)))
                .padding(12)
            }
        }
    }
}

struct Thumbstick: View {
    let input: PlayInput
    @State private var center: CGPoint?
    @State private var knob: CGSize = .zero
    private let radius: CGFloat = 60

    var body: some View {
        GeometryReader { geo in
            let rest = CGPoint(x: 110, y: geo.size.height - 110)
            let base = center ?? rest
            ZStack {
                Color.clear.contentShape(Rectangle())
                Circle()
                    .fill(.black.opacity(0.28))
                    .overlay(Circle().stroke(.white.opacity(0.55), lineWidth: 3))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(base)
                Circle()
                    .fill(.white.opacity(0.85))
                    .frame(width: 54, height: 54)
                    .shadow(color: .black.opacity(0.3), radius: 4)
                    .position(x: base.x + knob.width, y: base.y + knob.height)
            }
            .opacity(center == nil ? 0.55 : 1)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if center == nil { center = value.startLocation }
                        guard let c = center else { return }
                        var dx = value.location.x - c.x
                        var dy = value.location.y - c.y
                        let len = sqrt(dx * dx + dy * dy)
                        if len > radius { dx *= radius / len; dy *= radius / len }
                        knob = CGSize(width: dx, height: dy)
                        input.move = SIMD2(Float(dx / radius), Float(-dy / radius))
                    }
                    .onEnded { _ in
                        center = nil
                        knob = .zero
                        input.move = .zero
                    }
            )
        }
    }
}

struct JumpButton: View {
    let input: PlayInput
    @State private var pressed = false

    var body: some View {
        ZStack {
            Circle()
                .fill(.black.opacity(pressed ? 0.5 : 0.3))
                .overlay(Circle().stroke(.white.opacity(0.6), lineWidth: 3))
            Image(systemName: "arrow.up")
                .font(.system(size: 34, weight: .heavy))
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(width: 88, height: 88)
        .scaleEffect(pressed ? 0.92 : 1)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed { pressed = true }
                    input.jump = true
                }
                .onEnded { _ in
                    pressed = false
                    input.jump = false
                }
        )
    }
}

struct QuickBuildBar: View {
    @ObservedObject var editor: EditorState

    private var parts: [InsertableClass] {
        ClassInfo.insertable.filter { $0.category == "Parts" && $0.className != "Seat" }
    }

    var body: some View {
        VStack(spacing: 6) {
            if let placing = editor.placing {
                HStack(spacing: 6) {
                    Image(systemName: "hand.tap.fill")
                    Text("Tap a surface to place \(placing.label). Tap it again to stop.")
                }
                .font(.studio(12, .medium))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent.opacity(0.9)))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(parts) { c in
                        barButton(c.label, c.symbol, active: editor.placing == c) {
                            editor.placing = editor.placing == c ? nil : c
                        }
                    }
                    Rectangle().fill(Theme.panelBorder).frame(width: 1, height: 30).padding(.horizontal, 4)
                    barButton("Multi", "checklist", active: editor.multiSelect) { editor.multiSelect.toggle() }
                    barButton("Duplicate", "plus.square.on.square", active: false) { editor.duplicateSelection() }
                    barButton("Delete", "trash", active: false) { editor.deleteSelection() }
                }
                .padding(.horizontal, 6)
            }
            .frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panelHeader.opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.panelBorder))
            .frame(maxWidth: 560)
        }
        .padding(.bottom, 10)
        .padding(.horizontal, 10)
    }

    private func barButton(_ title: String, _ symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 17))
                Text(title).font(.studio(10, .medium)).lineLimit(1)
            }
            .foregroundStyle(active ? .white : Theme.textPrimary)
            .frame(minWidth: 54)
            .padding(.vertical, 6)
            .padding(.horizontal, 2)
            .background(RoundedRectangle(cornerRadius: 8).fill(active ? Theme.accent : .clear))
        }
    }
}
