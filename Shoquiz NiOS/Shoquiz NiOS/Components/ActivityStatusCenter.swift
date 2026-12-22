//
//  ActivityStatusCenter.swift
//  ActivityStatusCenter
//
//  Created by kat on 10/8/26.
//


import SwiftUI
import Combine

// MARK: - Shared status

@MainActor
final class ActivityStatusCenter: ObservableObject {
    static let shared = ActivityStatusCenter()
    private init() {}

    enum Kind { case generating, sending }

    struct Activity: Equatable {
        var kind: Kind
        var text: String
        var progress: Double?   // nil = indeterminate spinner
    }

    @Published private var generating: Activity?
    @Published private var sending: Activity?

    /// Sending wins if both are happening at once.
    var current: Activity? { sending ?? generating }

    // AI quiz generation
    func updateGeneration(_ text: String) {
        generating = Activity(kind: .generating, text: text, progress: nil)
    }
    func endGeneration() { generating = nil }

    // Quiz sending (progress 0...1, or nil if unknown)
    func updateSend(_ text: String = "Sending quiz…", progress: Double?) {
        sending = Activity(kind: .sending, text: text, progress: progress)
    }
    func endSend() { sending = nil }
}

// MARK: - Pill

struct ActivityPill: View {
    @ObservedObject private var center = ActivityStatusCenter.shared

    var body: some View {
        Group {
            if let activity = center.current {
                HStack(spacing: 10) {
                    if let p = activity.progress {
                        ProgressView(value: min(max(p, 0), 1))
                            .progressViewStyle(.circular)
                    } else {
                        ProgressView()
                    }

                    Text(activity.text)
                        .font(.subheadline)
                        .lineLimit(1)

                    if let p = activity.progress {
                        Text("\(Int((min(max(p, 0), 1)) * 100))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .modifier(PillBackground())
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: center.current)
        .padding(.top, 8)
        .allowsHitTesting(false)
    }
}

private struct PillBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: Capsule())
        } else {
            content
                .background(.thinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        }
    }
}