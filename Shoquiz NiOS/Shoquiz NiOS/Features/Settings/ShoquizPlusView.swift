//
//  ShoquizPlusView.swift
//  ShoquizPlusView
//
//  Created by kat.
//
import SwiftUI
import StoreKit

private struct PlusFeature: Identifiable {
    let id = UUID()
    let icon: String
    let tint: Color
    let title: String
    let detail: String
}

struct ShoquizPlusView: View {
    @ObservedObject private var store = StoreManager.shared
    @ObservedObject private var trial = TrialManager.shared
    @Environment(\.dismiss) private var dismiss

    // Add more Plus features here, one line each.
    private let features: [PlusFeature] = [
        PlusFeature(icon: "chart.bar.xaxis", tint: .orange, title: "Spaced Repetition System", detail: "Relearn things right as you're about to forget them."),
        PlusFeature(icon: "sparkles.square.filled.on.square", tint: .blue, title: "Teach Me", detail: "Use your selected AI model to teach you your quizzes."),
        PlusFeature(icon: "book.fill", tint: .yellow, title: "Dual Quiz Color", detail: "More Quiz Organization."),
        PlusFeature(icon: "eyedropper", tint: .accentColor, title: "Custom Accent Color", detail: "Tint the app to your liking."),
        PlusFeature(icon: "photo.fill",
                    tint: .pink,
                    title: "Library Backgrounds",
                    detail: "Make your library feel like yours."),
        PlusFeature(icon: "app.badge.fill",
                    tint: .green,
                    title: "Custom App Icons",
                    detail: "Pick the icon that fits your style."),
        // PlusFeature(icon: "star.fill", tint: .yellow, title: "Another feature", detail: "Short description."),
    ]

    var body: some View {
        ZStack(alignment: .topTrailing) {
            background

            ScrollView {
                VStack(spacing: 28) {
                    hero
                    if store.isPlus {
                        unlockedBadge
                    } else {
                        trialBanner
                    }
                    featureList
                    Spacer(minLength: 24)
                }
                .padding(.horizontal, 20)
                .padding(.top, 56)
                .frame(maxWidth: 560)          // keeps it tidy on iPad / Mac
                .frame(maxWidth: .infinity)
            }

            closeButton
        }
        .safeAreaInset(edge: .bottom) { bottomBar }
        .onAppear { trial.refresh() }
        .alert("Shoquiz+", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    // MARK: - Pieces

    private var background: some View {
        ZStack {
            Color(.systemBackground)
            LinearGradient(
                colors: [Color.accentColor.opacity(0.35),
                         Color.purple.opacity(0.15),
                         Color.clear],
                startPoint: .top,
                endPoint: .center
            )
        }
        .ignoresSafeArea()
    }

    private var hero: some View {
        VStack(spacing: 16) {
            Image("plus")
                .resizable()
                .scaledToFit()
                .frame(width: 112, height: 112)
                .shadow(color: Color.accentColor.opacity(0.45), radius: 24, y: 10)

            Text("Shoquiz+")
                .font(.system(size: 40, weight: .ultraLight))

            Text(ShoquizBuildMode.isSideStore ? "Every Shoquiz+ feature is included." : "One-time purchase. No subscription.")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial, in: Capsule())
        }
    }

    /// Shows trial status: days left while active, or a notice once it has ended.
    @ViewBuilder
    private var trialBanner: some View {
        if trial.isTrialActive {
            Label("Free trial: \(trial.daysLeft) day\(trial.daysLeft == 1 ? "" : "s") left",
                  systemImage: "gift.fill")
                .font(.headline)
                .foregroundColor(.orange)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.orange.opacity(0.15),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if trial.hasStarted {
            Label("Your free trial has ended", systemImage: "clock.badge.exclamationmark")
                .font(.headline)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity)
                .padding()
                .background(Color.secondary.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var featureList: some View {
        VStack(spacing: 0) {
            ForEach(Array(features.enumerated()), id: \.element.id) { index, feature in
                HStack(spacing: 14) {
                    if #available(iOS 16.0, *) {
                        Image(systemName: feature.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(feature.tint.gradient,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    } else {
                        Image(systemName: feature.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                            .background(feature.tint,
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(feature.title)
                            .font(.headline)
                        Text(feature.detail)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 12)
                .padding(.horizontal, 16)

                if index < features.count - 1 {
                    Divider().padding(.leading, 70)
                }
            }
        }
        .background(.regularMaterial,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var unlockedBadge: some View {
        Label("You have Shoquiz+. Thank you!", systemImage: "checkmark.seal.fill")
            .font(.headline)
            .foregroundColor(.green)
            .frame(maxWidth: .infinity)
            .padding()
            .background(Color.green.opacity(0.15),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.secondary)
                .frame(width: 32, height: 32)
                .background(.ultraThinMaterial, in: Circle())
        }
        .padding(16)
    }

    @ViewBuilder
    private var bottomBar: some View {
        if !store.isPlus && !ShoquizBuildMode.isSideStore {
            VStack(spacing: 10) {
                Button {
                    Task { await store.purchase() }
                } label: {
                    Group {
                        if store.isWorking {
                            ProgressView().tint(.white)
                        } else {
                            Text("Unlock for \(store.product?.displayPrice ?? "$6")")
                                .font(.headline.weight(.bold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .foregroundColor(.white)
                    .background(
                        LinearGradient(colors: [Color.accentColor, Color.purple],
                                       startPoint: .leading, endPoint: .trailing),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .shadow(color: Color.accentColor.opacity(0.4), radius: 12, y: 6)
                }
                .disabled(store.isWorking || store.product == nil)

                // Only offered if the trial has never been started
                if !trial.hasStarted {
                    Button {
                        trial.startTrial()
                    } label: {
                        Text("Try Free for \(TrialManager.trialDays) Days")
                            .font(.headline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(.regularMaterial,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .disabled(store.isWorking)
                }

                Button("Restore Purchase") {
                    Task { await store.restore() }
                }
                .font(.subheadline.weight(.semibold))
                .disabled(store.isWorking)
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
        }
    }
}
