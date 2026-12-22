//
//  TrophiesView.swift
//  TrophiesView
//
//  Created by kat on 6/19/26.
//
import SwiftUI
struct XPRingView: View {
    let quizPoints: Int
    private var level: Int {
        (quizPoints / 1000) + 1
    }
    private var progress: Double {
        Double(quizPoints % 1000) / 1000
    }
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(
                        Color.gray.opacity(0.25),
                        lineWidth: 18
                    )
                    .frame(
                        width: 140,
                        height: 140
                    )
                Circle()
                    .trim(
                        from: 0,
                        to: progress
                    )
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [
                                .orange,
                                .yellow,
                                .pink,
                                .orange
                            ]),
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(360)
                        ),
                        style: StrokeStyle(
                            lineWidth: 18,
                            lineCap: .round
                        )
                    )
                    .rotationEffect(
                        .degrees(-90)
                    )
                    .frame(
                        width: 140,
                        height: 140
                    )
                    .animation(
                        .spring,
                        value: progress
                    )
                VStack(spacing: 2) {
                    Text("Lv \(level)")
                        .font(.title.bold())
                    Text("\(quizPoints)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Text(
                "\(quizPoints % 1000) / 1000 XP"
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding()
    }
}
struct TrophiesView: View {
    let trophies: [Trophy]
    let quizPoints: Int
    var body: some View {
        List {
            XPRingView(
                quizPoints: quizPoints
            )
            .listRowBackground(
                Color.clear
            )
            if trophies.isEmpty {
                if #available(iOS 17.0, *) {
                    ContentUnavailableView(
                        "No Trophies Yet",
                        systemImage: "trophy"
                    )
                } else {
                    VStack(spacing: 12) {
                        Image(
                            systemName: "trophy"
                        )
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                        Text("No Trophies Yet")
                            .font(.headline)
                        Text(
                            "Complete quizzes to earn trophies."
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    }
                    .frame(
                        maxWidth: .infinity
                    )
                    .padding(.vertical, 30)
                }
            } else {
                Section("Trophies") {
                    ForEach(trophies) { trophy in
                        HStack(spacing: 16) {
                            RoundedRectangle(
                                cornerRadius: 16
                            )
                            .fill(trophy.color)
                            .frame(
                                width: 60,
                                height: 60
                            )
                            .overlay {
                                Image(
                                    systemName:
                                        "trophy.fill"
                                )
                                .font(.title2)
                                .foregroundStyle(
                                    .white
                                )
                            }
                            VStack(
                                alignment: .leading,
                                spacing: 4
                            ) {
                                Text(
                                    trophy.title
                                )
                                .font(.headline)
                                Text(
                                    trophy.subtitle
                                )
                                .font(.caption)
                                .foregroundStyle(
                                    .secondary
                                )
                            }
                            Spacer()
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            Section("Stats") {
                HStack {
                    Image(
                        systemName:
                            "star.fill"
                    )
                    .foregroundStyle(
                        .yellow
                    )
                    Text("Quiz Points")
                    Spacer()
                    Text(
                        "\(quizPoints)"
                    )
                    .fontWeight(
                        .bold
                    )
                }
            }
        }
        .navigationTitle("Trophies")
    }
}
