//
//  WhatsNewItem.swift
//  WhatsNewItem
//
//  Created by kat on 11/19/26.
//


import Combine
import SwiftUI

struct WhatsNewItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
    var custom: Bool = false   // true = icon is a custom symbol from Assets.xcassets
}

struct WhatsNewView: View {
    let showTrialOffer: Bool
    let onDone: () -> Void
    @ObservedObject private var trial = TrialManager.shared

    // Plus section color
    private let plusColor = Color(red: 1.0, green: 0.72, blue: 0.0)

    // Last day the "Try Classic mode" item shows is Dec 22, 2026
    // (cutoff is the start of Dec 23, local time)
    private static let freeTrialItemEnd: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 23
        return Calendar.current.date(from: c) ?? .distantFuture
    }()

    // Everyone gets these
    private var freeItems: [WhatsNewItem] {
        guard Date() < Self.freeTrialItemEnd else { return [] }
        return [
            .init(icon: "car.fill.badge.waveform", title: "Carplay App",
                  detail: "Use Shoquiz in your Car."),
            .init(icon: "app.dashed", title: "App Clip",
                  detail: "Try Shoquiz without Downloading"),
            .init(icon: "applewatch.watchface", title: "Apple Watch App",
                  detail: "Study when your phone isn't around.")
        ]
    }

    // Shoquiz+ only
    private let plusItems: [WhatsNewItem] = [
     //   .init(icon: "b4.square.fill", title: "Classic mode",
       //       detail: "Relive the old days of iOS 4!")
        .init(icon: "sparkles", title: "Teach Me Tab",
              detail: "Use Teach me without a Shoquiz."),
        .init(icon: "iphone.duo.seated", title: "iPhone Duo Laptop Pose",
              detail: "Classic Keyboard works in Laptop Pose now.")
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    
                    Text("What's New in Shoquiz")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 36)
                    
                    // MARK: Everyone
                    if !freeItems.isEmpty {
                        VStack(alignment: .leading, spacing: 20) {
                            ForEach(freeItems) { item in
                                row(item, tint: .accentColor)
                            }
                        }
                    }
                    
                    // MARK: Shoquiz+
                    if !plusItems.isEmpty {
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(spacing: 8) {
                                Image("plus")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 24)
                                Text("Shoquiz+")
                                    .font(.title3.bold())
                                    .foregroundColor(plusColor)
                                Spacer()
                            }
                            
                            ForEach(plusItems) { item in
                                row(item, tint: plusColor)
                            }
                            
                            if showTrialOffer {
                                Divider()
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Try Shoquiz+ free for \(TrialManager.trialDays) days")
                                        .font(.headline)
                                    Text("Get every Shoquiz+ feature with no purchase needed. Keep it afterwards with a one-time purchase.")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                    
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(plusColor.opacity(0.14))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18)
                                .stroke(plusColor.opacity(0.55), lineWidth: 1.5)
                        )
                        .cornerRadius(18)
                }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }

            // MARK: Buttons
            VStack(spacing: 10) {
                if showTrialOffer {
                    Button {
                        trial.startTrial()
                        onDone()
                    } label: {
                        Text("Start Free Trial")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(plusColor)
                            .foregroundColor(.black)
                            .cornerRadius(14)
                    }
                    Button("Maybe Later") { onDone() }
                } else {
                    Button {
                        onDone()
                    } label: {
                        Text("Continue")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.accentColor)
                            .foregroundColor(.white)
                            .cornerRadius(14)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 600)
        }
    }

    private func row(_ item: WhatsNewItem, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Group {
                if item.custom {
                    Image(item.icon)
                } else {
                    Image(systemName: item.icon)
                }
            }
            .font(.title2)
            .foregroundColor(tint)
            .frame(width: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.headline)
                Text(item.detail)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
    }
}

#Preview {
    Text(WhatsNewItem(icon: "star.fill", title: "Sample Title", detail: "Sample detail.").title)
}

