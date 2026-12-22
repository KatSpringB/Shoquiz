//
//  ClassroomShareSheet.swift
//  ClassroomShareSheet
//
//  Created by kat on 9/30/26.
//


import SwiftUI

// MARK: - Share sheet (for exporting results CSV)

struct ClassroomShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Teacher screen (mirror this via AirPlay)

struct ClassroomHostView: View {
    @StateObject private var host: ClassroomHost
    @Environment(\.presentationMode) private var presentation
    @State private var controlsVisible = true
    @State private var shareURL: URL?
    @State private var showShare = false

    init(quiz: LoadedQuiz, hostName: String) {
        _host = StateObject(wrappedValue: ClassroomHost(quiz: quiz, hostName: hostName))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ClassroomProjectorView(host: host)
                .onTapGesture { withAnimation { controlsVisible.toggle() } }

            if controlsVisible {
                controls.padding()
            }
        }
        .onAppear { host.openLobby() }
        .onDisappear { host.close() }
        .sheet(isPresented: $showShare) {
            if let u = shareURL { ClassroomShareSheet(items: [u]) }
        }
    }

    // MARK: controls

    private var controls: some View {
        VStack(spacing: 10) {
            if host.phase == .lobby {
                HStack {
                    Text("Nearby students").font(.subheadline)
                    Spacer()
                    Button("Invite all") { host.inviteAll() }
                        .disabled(host.nearby.isEmpty)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if host.nearby.isEmpty {
                            Text("Looking for students with Shoquiz open…")
                                .font(.footnote)
                                .opacity(0.7)
                        }
                        ForEach(host.nearby, id: \.self) { name in
                            Button { host.invite(name) } label: {
                                Text(chipLabel(name))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(16)
                            }
                        }
                    }
                }

                Toggle("Let students save the quiz at the end", isOn: $host.allowStudentSave)
                Stepper("Time per question: \(host.secondsPerQuestion)s",
                        value: $host.secondsPerQuestion, in: 5...120, step: 5)
            }

            HStack(spacing: 16) {
                Button("Exit") { presentation.wrappedValue.dismiss() }
                Spacer()
                primaryButton
            }
        }
        .padding()
        .background(Color.black.opacity(0.65))
        .cornerRadius(16)
        .foregroundColor(.white)
    }

    @ViewBuilder private var primaryButton: some View {
        switch host.phase {
        case .lobby:
            Button("Start (\(host.players.count) joined)") { host.start() }
                .disabled(host.players.isEmpty)
        case .question:
            Button("End question") { host.reveal() }
        case .reveal:
            Button(host.currentIndex + 1 < host.quiz.questions.count ? "Next question" : "Finish") {
                host.next()
            }
        case .finished:
            Button("Export results (CSV)") {
                if let u = host.resultsCSV() {
                    shareURL = u
                    showShare = true
                }
            }
        }
    }

    private func chipLabel(_ name: String) -> String {
        if host.players.contains(where: { $0.name == name }) { return "✓ \(name)" }
        if host.invited.contains(name) { return "… \(name)" }
        return name
    }
}

// MARK: - Big-screen view

struct ClassroomProjectorView: View {
    @ObservedObject var host: ClassroomHost
    private let tileColors: [Color] = [.red, .blue, .orange, .green]

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.08, green: 0.08, blue: 0.3), .black],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            content
                .padding(.horizontal, 32)
                .padding(.top, 32)
                .padding(.bottom, host.phase == .lobby ? 260 : 130)   // room for the controls
                .foregroundColor(.white)
        }
    }

    @ViewBuilder private var content: some View {
        switch host.phase {
        case .lobby: lobby
        case .question: question
        case .reveal: reveal
        case .finished: finished
        }
    }

    // MARK: lobby

    private var lobby: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text(host.quiz.title)
                    .font(.system(size: 44, weight: .bold))
                    .multilineTextAlignment(.center)
                Text("Waiting for students to accept their invite…")
                    .font(.title2)
                Text("\(host.players.count) joined")
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140))], spacing: 12) {
                    ForEach(host.players) { p in
                        Text(p.name)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.15))
                            .cornerRadius(20)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: question

    private var question: some View {
        VStack(spacing: 24) {
            HStack {
                Text("Question \(host.currentIndex + 1)/\(host.quiz.questions.count)")
                Spacer()
                Text("\(host.answeredCount)/\(host.players.count) answered")
                Text("\(host.secondsLeft)")
                    .font(.system(size: 52, weight: .bold))
                    .padding(.leading, 16)
            }
            .font(.title3)

            Text(host.current.prompt)
                .font(.system(size: 40, weight: .semibold))
                .multilineTextAlignment(.center)

            Spacer()

            if host.current.type == "2choice" {
                choiceGrid(host.current.choices, correct: nil)
            } else {
                Text("Answer on your device")
                    .font(.title2)
                    .opacity(0.7)
            }

            Spacer()
        }
    }

    // MARK: reveal

    private var reveal: some View {
        VStack(spacing: 18) {
            Text(host.current.prompt)
                .font(.system(size: 30, weight: .semibold))
                .multilineTextAlignment(.center)

            if host.current.isGraded {
                Text("Answer: \(host.current.answer)")
                    .font(.system(size: 44, weight: .bold))
                    .foregroundColor(.green)
            }

            if host.current.type == "2choice" {
                choiceGrid(host.current.choices, correct: host.current.answer)
            }

            if !host.current.explanation.isEmpty {
                Text(host.current.explanation)
                    .font(.title2)
                    .multilineTextAlignment(.center)
            }

            Divider().background(Color.white)

            leaderboardList(limit: 5)

            Spacer()
        }
    }

    // MARK: finished

    private var finished: some View {
        VStack(spacing: 20) {
            Text("Final results 🏆")
                .font(.system(size: 48, weight: .bold))
            leaderboardList(limit: 10)
            Spacer()
        }
    }

    // MARK: pieces

    private func choiceGrid(_ choices: [String], correct: String?) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
            ForEach(Array(choices.enumerated()), id: \.offset) { i, c in
                Text(c)
                    .font(.title)
                    .frame(maxWidth: .infinity, minHeight: 90)
                    .background(tileColors[i % tileColors.count])
                    .cornerRadius(16)
                    .opacity(correct == nil || c == correct ? 1 : 0.25)
            }
        }
    }

    private func leaderboardList(limit: Int) -> some View {
        VStack(spacing: 8) {
            ForEach(Array(host.ranked.prefix(limit).enumerated()), id: \.offset) { i, p in
                HStack {
                    Text("\(i + 1)").frame(width: 40)
                    Text(p.name)
                    Spacer()
                    Text("\(p.score)").fontWeight(.bold)
                }
                .font(.title2)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.12))
                .cornerRadius(12)
            }
        }
    }
}
