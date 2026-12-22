//
//  QuizEntity.swift
//  QuizEntity
//
//  Created by kat on 11/22/26.
//


import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Configuration (pick a quiz)

struct QuizEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Quiz"
    static let defaultQuery = QuizEntityQuery()

    var id: String
    var title: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)")
    }
}

struct QuizEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [QuizEntity] {
        WatchWidgetShared.load()
            .filter { identifiers.contains($0.id) }
            .map { QuizEntity(id: $0.id, title: $0.title) }
    }

    func suggestedEntities() async throws -> [QuizEntity] {
        WatchWidgetShared.load().map { QuizEntity(id: $0.id, title: $0.title) }
    }
}

struct SelectQuizIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Quiz"
    static let description = IntentDescription("Pick the quiz this complication opens.")

    @Parameter(title: "Quiz")
    var quiz: QuizEntity?
}

// MARK: - Timeline

struct QuizEntry: TimelineEntry {
    let date: Date
    let quiz: SharedWatchQuiz?
}

struct QuizProvider: AppIntentTimelineProvider {
    typealias Entry = QuizEntry
    typealias Intent = SelectQuizIntent

    func placeholder(in context: Context) -> QuizEntry {
        QuizEntry(
            date: .now,
            quiz: SharedWatchQuiz(id: "placeholder", title: "Quiz", colorIndex: 7, symbolIndex: 0)
        )
    }
    func recommendations() -> [AppIntentRecommendation<SelectQuizIntent>] {
        // Always offer a default so the complication can be added even before
        // any quizzes are shared (or if the App Group isn't working yet).
        // With no quiz selected, the complication follows the first quiz.
        var result: [AppIntentRecommendation<SelectQuizIntent>] = [
            AppIntentRecommendation(intent: SelectQuizIntent(), description: "First quiz")
        ]

        for quiz in WatchWidgetShared.load() {
            let intent = SelectQuizIntent()
            intent.quiz = QuizEntity(id: quiz.id, title: quiz.title)
            result.append(AppIntentRecommendation(intent: intent, description: quiz.title))
        }

        return result
    }

    func snapshot(for configuration: SelectQuizIntent, in context: Context) async -> QuizEntry {
        entry(for: configuration)
    }

    func timeline(for configuration: SelectQuizIntent, in context: Context) async -> Timeline<QuizEntry> {
        Timeline(entries: [entry(for: configuration)], policy: .never)
    }

    private func entry(for configuration: SelectQuizIntent) -> QuizEntry {
        let all = WatchWidgetShared.load()

        if let selected = configuration.quiz {
            // Selected quiz was deleted -> show "choose a quiz"
            return QuizEntry(date: .now, quiz: all.first { $0.id == selected.id })
        }

        // Nothing picked yet -> first quiz
        return QuizEntry(date: .now, quiz: all.first)
    }
}

// MARK: - View

struct QuizComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: QuizEntry

    var body: some View {
        Group {
            if let quiz = entry.quiz {
                content(for: quiz)
            } else {
                emptyContent
            }
        }
        .widgetURL(entry.quiz.flatMap { WatchWidgetShared.openURL(for: $0) })
    }

    @ViewBuilder
    private func symbol(for quiz: SharedWatchQuiz) -> some View {
        WatchQuizStyle.symbols[quiz.symbolIndex % WatchQuizStyle.symbols.count].image
    }

    private func color(for quiz: SharedWatchQuiz) -> Color {
        WatchQuizStyle.colors[quiz.colorIndex % WatchQuizStyle.colors.count]
    }

    @ViewBuilder
    private func content(for quiz: SharedWatchQuiz) -> some View {
        switch family {

        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                symbol(for: quiz)
                    .font(.title3)
                    .foregroundStyle(color(for: quiz))
                    .widgetAccentable()
            }

        case .accessoryRectangular:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(color(for: quiz))
                    .frame(width: 34, height: 34)
                    .overlay {
                        symbol(for: quiz)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundStyle(.white)
                    }
                    .widgetAccentable()

                VStack(alignment: .leading, spacing: 2) {
                    Text(quiz.title)
                        .font(.headline)
                        .lineLimit(2)
                        .widgetAccentable()
                    Text("Tap to play")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

        case .accessoryCorner:
            symbol(for: quiz)
                .font(.title3)
                .foregroundStyle(color(for: quiz))
                .widgetAccentable()
                .widgetLabel {
                    Text(quiz.title)
                }

        case .accessoryInline:
            // Inline only supports system symbols, so fall back to plain text for custom ones.
            if case .system(let name) = WatchQuizStyle.symbols[quiz.symbolIndex % WatchQuizStyle.symbols.count] {
                Label(quiz.title, systemImage: name)
            } else {
                Text(quiz.title)
            }

        default:
            Text(quiz.title)
        }
    }

    @ViewBuilder
    private var emptyContent: some View {
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("Shoquiz").font(.headline)
                Text("Choose a quiz").font(.caption2).foregroundStyle(.secondary)
            }
        case .accessoryInline:
            Text("Choose a quiz")
        case .accessoryCorner:
            Image(systemName: "questionmark.circle")
                .widgetLabel { Text("Choose a quiz") }
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "questionmark")
            }
        }
    }
}

// MARK: - Widget + bundle

struct QuizComplication: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: WatchWidgetShared.widgetKind,
            intent: SelectQuizIntent.self,
            provider: QuizProvider()
        ) { entry in
            QuizComplicationView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Quiz")
        .description("Open a quiz right from your watch face.")
        .supportedFamilies([
            .accessoryCircular,
            .accessoryRectangular,
            .accessoryCorner,
            .accessoryInline
        ])
    }
}

@main
struct ShoquizWatchWidgets: WidgetBundle {
    var body: some Widget {
        QuizComplication()
    }
}
