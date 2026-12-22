//
//  GlassPicker.swift
//  Git-Y
//
//  Created by kat on 11/26/26.
//


import SwiftUI

struct GlassPicker<Tag: Hashable>: View {
    @Binding var selection: Tag
    let items: [(Tag, String)]

    @State private var dragX: CGFloat?        // pill position while dragging
    @State private var dragStartX: CGFloat = 0
    @State private var isDragging = false

    private let inset: CGFloat = 3
    private let height: CGFloat = 30

    private var selectedIndex: Int {
        items.firstIndex { $0.0 == selection } ?? 0
    }

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            GeometryReader { geo in
                let count = max(items.count, 1)
                let segW = max((geo.size.width - inset * 2) / CGFloat(count), 1)
                let maxX = segW * CGFloat(count - 1)
                let restingX = segW * CGFloat(selectedIndex)
                let pillX = dragX ?? restingX
                let highlighted = min(max(Int((pillX / segW).rounded()), 0), count - 1)

                let drag = DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if !isDragging {
                            isDragging = true
                            let pressedOnPill = (v.startLocation.x - inset) >= restingX
                                && (v.startLocation.x - inset) <= restingX + segW
                            // Grab the pill if pressed on it, otherwise center it under the pointer.
                            dragStartX = pressedOnPill
                                ? restingX
                                : min(max(v.startLocation.x - inset - segW / 2, 0), maxX)
                        }
                        if abs(v.translation.width) > 4 || dragX != nil {
                            dragX = min(max(dragStartX + v.translation.width, 0), maxX)
                        }
                    }
                    .onEnded { v in
                        let target: Int
                        if let x = dragX {
                            // A little momentum so flicks carry to the next segment.
                            let extra = (v.predictedEndTranslation.width - v.translation.width) * 0.3
                            let projected = min(max(x + extra, 0), maxX)
                            target = Int((projected / segW).rounded())
                        } else {
                            // Plain click: pick the segment under the pointer.
                            target = Int(((v.location.x - inset) / segW).rounded(.down))
                        }
                        let idx = min(max(target, 0), count - 1)

                        withAnimation(.bouncy(duration: 0.35)) {
                            dragX = nil
                            if items.indices.contains(idx) { selection = items[idx].0 }
                        }
                        isDragging = false
                    }

                ZStack(alignment: .leading) {
                    // Sliding glass pill
                    Color.clear
                        .frame(width: segW, height: height)
                        .glassEffect(
                            .regular.tint(Color.primary.opacity(0.16)).interactive(),
                            in: .capsule
                        )
                        .offset(x: pillX)

                    // Labels
                    HStack(spacing: 0) {
                        ForEach(items.indices, id: \.self) { i in
                            Text(items[i].1)
                                .font(.callout.weight(i == highlighted ? .semibold : .regular))
                                .lineLimit(1)
                                .frame(width: segW, height: height)
                        }
                    }
                }
                .padding(inset)
                .frame(width: geo.size.width, height: height + inset * 2)
                .glassEffect(.regular, in: .capsule)
                .contentShape(.capsule)
                .gesture(drag)
                .animation(.bouncy(duration: 0.35), value: selection)
            }
            .frame(height: height + inset * 2)
        }
    }
}
