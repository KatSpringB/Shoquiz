//
//  DebugTrophiesView.swift
//  DebugTrophiesView
//
//  Created by kat on 8/17/26.
//
import SwiftUI
import Combine
struct DebugTrophiesView: View {
    @ObservedObject var vm: ShoquizViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var pointsText: String = ""
    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    debugContent
                }
            } else {
                NavigationView {
                    debugContent
                }
                .navigationViewStyle(.stack)
            }
        }
    }
    // MARK: - Content
    private var debugContent: some View {
        Form {
            // MARK: Quiz Points
            Section("Quiz Points") {
                TextField("Points", text: $pointsText)
                    .keyboardType(.numberPad)
                Button("Set Points") {
                    if let value = Int(pointsText) {
                        vm.setQuizPoints(value)
                    }
                }
                Stepper(
                    "Adjust: \(vm.quizPoints)",
                    value: Binding(
                        get: { vm.quizPoints },
                        set: { vm.setQuizPoints($0) }
                    ),
                    in: 0...1_000_000_000,
                    step: 100
                )
            }
            // MARK: Trophies
            Section("Trophies") {
                ForEach(
                    ShoquizViewModel.allTrophyDefinitions,
                    id: \.title
                ) { def in
                    Toggle(
                        def.title,
                        isOn: Binding(
                            get: {
                                vm.trophies.contains {
                                    $0.title == def.title
                                }
                            },
                            set: { newValue in
                                vm.setTrophyOverride(
                                    def.title,
                                    unlocked: newValue
                                )
                            }
                        )
                    )
                }
            }
            // MARK: Overrides
            Section {
                Button(
                    "Clear All Overrides",
                    role: .destructive
                ) {
                    for def in ShoquizViewModel.allTrophyDefinitions {
                        UserDefaults.standard.removeObject(
                            forKey: "trophyOverride-\(def.title)"
                        )
                    }
                    vm.objectWillChange.send()
                }
            } footer: {
                Text(
                    "Removes manual toggles so trophies go back to being based on points only."
                )
            }
        }
        .navigationTitle("Debug Trophies")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                closeButton
            }
        }
        .onAppear {
            pointsText = "\(vm.quizPoints)"
        }
    }
    // MARK: - Close Button
    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            if #available(iOS 16.0, *) {
                Label("Close", systemImage: "xmark")
            } else {
                Image(systemName: "xmark")
                    .accessibilityLabel("Close")
            }
        }
    }
}
