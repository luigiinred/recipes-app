import RecipeKit
import SwiftUI

/// The letters down the side of a list in name order. Dragging over them jumps to each, with the letter in a bubble beside the finger.
struct LetterStrip: View {
    static let width: CGFloat = 20

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accentInk) private var accent
    let letters: [String]
    let paper: Paper
    let jump: (String) -> Void
    @GestureState private var isDragging = false
    @State private var current: Int?
    @State private var spoken = 0

    var body: some View {
        GeometryReader { space in
            let scale = LetterScale(height: space.size.height, count: letters.count)
            ZStack(alignment: .top) {
                ForEach(Array(letters.enumerated()), id: \.element) { index, letter in
                    let isOn = isDragging && index == current
                    if isOn || index.isMultiple(of: scale.step) {
                        Text(letter)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(isOn ? paper.label : accent)
                            .frame(width: 18, height: 18)
                            .background { if isOn { Circle().fill(paper.fill) } }
                            .position(x: Self.width / 2, y: scale.middle(of: index))
                            .zIndex(isOn ? 1 : 0)
                    }
                }
            }
            .frame(width: Self.width, height: scale.height)
            .overlay(alignment: .topTrailing) {
                if isDragging, let current, letters.indices.contains(current) {
                    bubble(letters[current]).offset(x: -Self.width - 14, y: scale.middle(of: current) - 32)
                }
            }
            .contentShape(Rectangle().inset(by: -6))
            .gesture(DragGesture(minimumDistance: 0)
                .updating($isDragging) { _, isDragging, _ in isDragging = true }
                .onChanged { drag in if let index = scale.index(at: drag.location.y) { move(to: index) } }
                .onEnded { _ in current = nil })
            .frame(maxHeight: .infinity)
        }
        .frame(width: Self.width)
        .animation(reduceMotion ? Motion.reduced : Motion.place, value: isDragging)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Letters")
        .accessibilityValue(letters.indices.contains(spoken) ? letters[spoken] : "")
        .accessibilityAdjustableAction { direction in
            guard !letters.isEmpty else { return }
            spoken = min(max(spoken + (direction == .increment ? 1 : -1), 0), letters.count - 1)
            jump(letters[spoken])
        }
    }

    private func move(to index: Int) {
        guard index != current else { return }
        current = index
        spoken = index
        Haptic.tick.play()
        jump(letters[index])
    }

    private func bubble(_ letter: String) -> some View {
        Text(letter)
            .appFont(.title, weight: .heavy)
            .foregroundStyle(paper.label)
            .dynamicTypeSize(.large)
            .frame(width: 64, height: 64)
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 32, bottomLeadingRadius: 32, bottomTrailingRadius: 6, topTrailingRadius: 32)
                    .fill(paper.fill)
                    .rotationEffect(.degrees(-45))
            }
            .transition(reduceMotion ? .opacity : .scale(scale: 0.5, anchor: .trailing).combined(with: .opacity))
            .allowsHitTesting(false)
    }
}
