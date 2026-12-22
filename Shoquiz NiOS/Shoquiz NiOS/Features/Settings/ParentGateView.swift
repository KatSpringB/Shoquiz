//
//  ParentGateView.swift
//  ParentGateView
//
//  Created by kat on 9/25/26.
//


import SwiftUI

// MARK: - Parent Gate (multiplication challenge)

struct ParentGateView: View {
    let onSuccess: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var a = Int.random(in: 3...9)
    @State private var b = Int.random(in: 3...9)
    @State private var answer = ""
    @State private var showWrong = false
    @FocusState private var fieldFocused: Bool

    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                Spacer()

                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 50))
                    .foregroundStyle(.secondary)

                Text("Parent Check")
                    .font(.title2.bold())

                Text("Solve this to continue:")
                    .foregroundStyle(.secondary)

                Text("\(a) × \(b) = ?")
                    .font(.system(size: 40, weight: .bold, design: .rounded))

                TextField("Answer", text: $answer)
                    .keyboardType(.numberPad)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 140)
                    .multilineTextAlignment(.center)
                    .focused($fieldFocused)

                if showWrong {
                    Text("Not quite — try again.")
                        .foregroundStyle(.red)
                        .font(.caption)
                }

                Button("Continue") {
                    if Int(answer) == a * b {
                        onSuccess()
                    } else {
                        showWrong = true
                        answer = ""
                        a = Int.random(in: 3...9)
                        b = Int.random(in: 3...9)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(answer.trimmingCharacters(in: .whitespaces).isEmpty)

                Spacer()
                Spacer()
            }
            .padding()
            .onAppear { fieldFocused = true }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

// MARK: - Parent Settings (unlocked after the gate)

struct ParentSettingsView: View {
    @Binding var normalTabNames: Bool
    @Binding var normalText: Bool
    @Binding var normalCards: Bool
    let onOpenMaker: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            Form {
                Section("Simple Mode Display") {
                    Toggle("Use Normal Tab Names", isOn: $normalTabNames)
                    Toggle("Use Normal Text Sizes", isOn: $normalText)
                    Toggle("Use Normal Library Cards", isOn: $normalCards)
                }

                Section {
                    Button {
                        dismiss()
                        onOpenMaker()
                    } label: {
                        Label("Open Maker", systemImage: "hammer.fill")
                    }
                } footer: {
                    Text("Maker isn't shown to kids in Simple Mode. Opening it here gives you one-time access without changing the child's tabs.")
                }
            }
            .navigationTitle("Parent Settings")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}
