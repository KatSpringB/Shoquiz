//
//  CarPlayVoiceStatusBanner.swift
//  CarPlayVoiceStatusBanner
//
//  Created by kat.
//
import SwiftUI

@available(iOS 26.4, *)
struct CarPlayVoiceStatusBanner: View {
    @ObservedObject var status: CarPlayVoiceStatusCenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image("sparkles.bubble.left.fill")
                .font(.title2)
                .foregroundStyle(.tint)
                .symbolEffect(.breathe, isActive: status.phase == .thinking && !reduceMotion)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(status.quizTitle)
                    .font(.headline)
                    .lineLimit(2)

                Text(status.phase.title)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(.quaternary, lineWidth: 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Text("CarPlay quiz in progress. \(status.quizTitle). \(status.phase.accessibilityDescription).")
        )
        .allowsHitTesting(false)
    }
}
