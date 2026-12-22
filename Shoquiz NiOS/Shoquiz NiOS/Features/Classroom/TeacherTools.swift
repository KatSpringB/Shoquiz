//
//  TeacherTools.swift
//  TeacherTools
//
//  Created by kat on 9/28/26.
//


import SwiftUI
import UIKit

enum TeacherTools {

    static func answerText(for q: Question) -> String {
        if q.type.contains("blank") {
            return (q.blank ?? []).joined(separator: " / ")
        }
        if q.type.contains("html") {
            return q.refrence?.first ?? ""
        }
        if q.type.contains("typed") || q.type.contains("explain") {
            return (q.answers ?? []).joined(separator: " / ")
        }
        return (q.checkanswers ?? [])
            .flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
            .joined(separator: " / ")
    }

    static func wrongAnswers(for q: Question) -> [String] {
        (q.wronganswers ?? [])
            .flatMap { $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
    }

    static func promptText(for q: Question) -> String {
        if q.type.contains("blank") {
            return (q.start?.first ?? "") + " ____ " + (q.end?.first ?? "")
        }
        return q.prompts.first ?? ""
    }

    static func graderLogic(for q: Question) -> String? {
        if q.type.contains("explain") { return ExplainQuestionAI.gradingInstructions }
        if q.type.contains("html") { return HTMLQuestionAI.gradingInstructions }
        return nil
    }

    static func exportText(title: String, questions: [(String, Question)]) -> String {
        var out = "\(title) — Answer Key\n\n"
        for (index, item) in questions.enumerated() {
            let (key, q) = item
            out += "\(index + 1). \(key)\n"
            out += "   Q: \(promptText(for: q))\n"
            out += "   A: \(answerText(for: q))\n\n"
        }
        return out
    }
}

// MARK: - Answer box shown under each question

struct TeacherAnswerBox: View {
    let question: Question
    @State private var showLogic = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Answer", systemImage: "checkmark.seal.fill")
                .font(.caption.bold())
                .foregroundStyle(.green)

            Text(TeacherTools.answerText(for: question))
                .font(question.type.contains("html")
                      ? .system(.footnote, design: .monospaced)
                      : .body)

            let wrong = TeacherTools.wrongAnswers(for: question)
            if !wrong.isEmpty {
                Text("Wrong options: " + wrong.joined(separator: ", "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if TeacherTools.graderLogic(for: question) != nil {
                Button {
                    showLogic = true
                } label: {
                    Label("How this is graded", systemImage: "brain")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
        .sheet(isPresented: $showLogic) {
            TeacherGraderLogicView(question: question)
        }
    }
}

// MARK: - Grader logic viewer

struct TeacherGraderLogicView: View {
    let question: Question
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    section("Question", TeacherTools.promptText(for: question))
                    section(
                        question.type.contains("html") ? "Reference code" : "Reference answer",
                        TeacherTools.answerText(for: question)
                    )
                    section(
                        "Grading instructions given to the selected AI model",
                        TeacherTools.graderLogic(for: question) ?? "This question is graded by exact match."
                    )
                    section(
                        "What the model receives",
                        "The question, the reference answer/code, and the student's answer. It returns a single true/false. If the model is unavailable, the question is skipped and not counted."
                    )
                }
                .padding()
            }
            .navigationTitle("Grader Logic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            Text(body).font(.callout).textSelection(.enabled)
        }
    }
}

// MARK: - Full answer key



struct TeacherAnswerKeyView: View {
    let title: String
    let questions: [(String, Question)]
    let onDone: () -> Void
    @AppStorage("libraryMode")
    private var libraryModeRaw: String = LibraryMode.projects.rawValue

    private var libraryMode: LibraryMode {
        LibraryMode(rawValue: libraryModeRaw) ?? .projects
    }

    private var teacherMode: Bool {
        libraryMode == .teacher
    }

    @State private var exportURL: IdentifiableURL?

    var body: some View {
        List {
            ForEach(Array(questions.enumerated()), id: \.offset) { index, item in
                let q = item.1
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(index + 1). \(TeacherTools.promptText(for: q))")
                        .font(.headline)
                    Text(TeacherTools.answerText(for: q))
                        .font(q.type.contains("html")
                              ? .system(.footnote, design: .monospaced)
                              : .body)
                        .foregroundStyle(.green)
                    if teacherMode {
                    if let logic = TeacherTools.graderLogic(for: q) {
                        DisclosureGroup("Grader logic") {
                            Text(logic).font(.caption).foregroundStyle(.secondary)
                        }
                        .font(.caption)
                    }
                }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                if teacherMode {
                Button {
                    let text = TeacherTools.exportText(title: title, questions: questions)
                    let url = FileManager.default.temporaryDirectory
                        .appendingPathComponent("\(title) Answer Key.txt")
                    try? text.write(to: url, atomically: true, encoding: .utf8)
                    exportURL = IdentifiableURL(url: url)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Done") { onDone() }
            }
        }
        .sheet(item: $exportURL) { wrapped in
            ShareSheet(items: [wrapped.url])
        }
    }
}
