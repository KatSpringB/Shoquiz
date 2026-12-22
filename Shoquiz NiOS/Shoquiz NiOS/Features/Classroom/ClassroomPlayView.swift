//
//  ClassroomPlayView.swift
//  ClassroomPlayView
//
//  Created by kat on 9/30/26.
//


import SwiftUI
import Combine

struct ClassroomPlayView: View {
    @ObservedObject var client: ClassroomClient
    @State private var typed = ""

    var body: some View {
        NavigationView {
            content
                .navigationBarTitle(client.classTitle, displayMode: .inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Leave") { client.leave() }
                    }
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch client.phase {
        case .idle, .joining:
            VStack(spacing: 12) { ProgressView(); Text("Joining…") }
        case .lobby: lobby
        case .question: questionView
        case .reveal: revealView
        case .finished: finishedView
        }
    }

    private var lobby: some View {
        VStack(spacing: 16) {
            Text("You're in! Waiting for the teacher to start…")
            List(client.lobbyPlayers) { Text($0.name) }
        }
        .padding()
    }

    @ViewBuilder private var questionView: some View {
        if let q = client.question {
            VStack(spacing: 20) {
                HStack {
                    Text("Q\(q.index + 1)/\(q.total)")
                    Spacer()
                    Text("\(client.secondsLeft)s").font(.title.bold())
                }
                Text(q.prompt).font(.title2).multilineTextAlignment(.center)
                if client.hasAnswered {
                    Spacer()
                    Text("Answer locked in ✅").font(.headline)
                    Text("Waiting for everyone…").foregroundColor(.secondary)
                } else if q.type == "2choice" {
                    ForEach(Array(q.choices.enumerated()), id: \.offset) { _, c in
                        Button { client.submit(c) } label: {
                            Text(c).frame(maxWidth: .infinity).padding()
                                .background(Color.accentColor).foregroundColor(.white).cornerRadius(12)
                        }
                    }
                } else {
                    TextField("Your answer", text: $typed)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    Button("Submit") { client.submit(typed); typed = "" }
                }
                Spacer()
            }
            .padding()
        }
    }

    private var revealView: some View {
        VStack(spacing: 16) {
            if let q = client.question, ["typed", "2choice", "blank"].contains(q.type) {
                Text(client.wasCorrect == true ? "Correct! +\(client.gained)" : "Not quite")
                    .font(.largeTitle.bold())
                    .foregroundColor(client.wasCorrect == true ? .green : .red)
                Text("Your score: \(client.myScore)")
                Text("Answer: \(client.correctAnswer)").font(.headline)
            }
            if !client.explanation.isEmpty {
                Text(client.explanation).multilineTextAlignment(.center)
            }
            Spacer()
            Text("Waiting for the teacher…").foregroundColor(.secondary)
        }
        .padding()
    }

    private var finishedView: some View {
        VStack(spacing: 14) {
            Text("Final results 🏆").font(.title.bold())
            List {
                ForEach(Array(client.leaderboard.enumerated()), id: \.offset) { i, p in
                    HStack {
                        Text("\(i + 1)")
                        Text(p.name).fontWeight(p.name == client.myName ? .bold : .regular)
                        Spacer()
                        Text("\(p.score)")
                    }
                }
            }
            if client.quizFile != nil {
                Button(client.saved ? "Saved to your library ✓" : "Save quiz to library") { client.saveQuiz() }
                    .disabled(client.saved)
            } else {
                Text("Your teacher didn't share the quiz file.").foregroundColor(.secondary)
            }
            Button("Done") { client.leave() }.padding(.bottom)
        }
    }
}
