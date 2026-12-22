//
//  ShoquizWidgets.swift
//  ShoquizWidgets
//
//  Created by kat on 8/19/26.
//

import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Quick Launch Configuration

struct QuickLaunchConfiguration: WidgetConfigurationIntent {

    static var title: LocalizedStringResource =
        "Quick Launch Settings"

    static var description = IntentDescription(
        "Choose how many rows and columns to show in Quick Launch."
    )

    @Parameter(
        title: "Rows",
        default: 0
    )
    var rows: Int

    @Parameter(
        title: "Columns",
        default: 0
    )
    var columns: Int
}

// MARK: - Timeline Entry

struct ShoquizEntry: TimelineEntry {

    let date: Date
    let data: SharedWidgetData
    let configuration: QuickLaunchConfiguration
}

// MARK: - Quick Launch Provider

struct ShoquizProvider: AppIntentTimelineProvider {

    func placeholder(
        in context: Context
    ) -> ShoquizEntry {

        ShoquizEntry(
            date: Date(),
            data: WidgetSharedStore.load(),
            configuration: QuickLaunchConfiguration()
        )
    }

    func snapshot(
        for configuration: QuickLaunchConfiguration,
        in context: Context
    ) async -> ShoquizEntry {

        ShoquizEntry(
            date: Date(),
            data: WidgetSharedStore.load(),
            configuration: configuration
        )
    }

    func timeline(
        for configuration: QuickLaunchConfiguration,
        in context: Context
    ) async -> Timeline<ShoquizEntry> {

        let entry = ShoquizEntry(
            date: Date(),
            data: WidgetSharedStore.load(),
            configuration: configuration
        )

        return Timeline(
            entries: [entry],
            policy: .never
        )
    }
}

// MARK: - XP Provider

struct XPProvider: TimelineProvider {

    func placeholder(
        in context: Context
    ) -> ShoquizEntry {

        ShoquizEntry(
            date: Date(),
            data: WidgetSharedStore.load(),
            configuration: QuickLaunchConfiguration()
        )
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (ShoquizEntry) -> Void
    ) {

        completion(
            ShoquizEntry(
                date: Date(),
                data: WidgetSharedStore.load(),
                configuration: QuickLaunchConfiguration()
            )
        )
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<ShoquizEntry>) -> Void
    ) {

        let entry = ShoquizEntry(
            date: Date(),
            data: WidgetSharedStore.load(),
            configuration: QuickLaunchConfiguration()
        )

        let timeline = Timeline(
            entries: [entry],
            policy: .never
        )

        completion(timeline)
    }
}

// MARK: - Shared Visual Helpers

func widgetColor(for index: Int) -> Color {

    let names = WidgetSharedStore.widgetColorNames

    guard names.indices.contains(index) else {
        return .accentColor
    }

    switch names[index] {

    case "red":
        return .red

    case "orange":
        return .orange

    case "yellow":
        return .yellow

    case "green":
        return .green

    case "mint":
        return .mint

    case "teal":
        return .teal

    case "cyan":
        return .cyan

    case "blue":
        return .blue

    case "indigo":
        return .indigo

    case "purple":
        return .purple

    case "pink":
        return .pink

    case "brown":
        return .brown

    default:
        return .accentColor
    }
}

func widgetSecondaryColor(for index: Int) -> Color {
    widgetColor(for: index)
}

func widgetGradient(
    colorIndex: Int,
    secondaryColorIndex: Int
) -> LinearGradient {

    LinearGradient(
        colors: [
            widgetColor(for: colorIndex),
            widgetSecondaryColor(for: secondaryColorIndex)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

func widgetSymbol(for index: Int) -> String {

    let symbols = WidgetSharedStore.widgetSymbols

    return symbols.indices.contains(index)
        ? symbols[index]
        : "book.fill"
}

// MARK: - Quick Launch Entry View

struct QuickLaunchEntryView: View {

    @Environment(\.widgetFamily)
    private var family

    @Environment(\.widgetRenderingMode)
    private var widgetRenderingMode

    let entry: ShoquizEntry

    // MARK: Configuration

    private var configuration: QuickLaunchConfiguration {
        entry.configuration
    }

    // MARK: Maximum Layout

    private var maximumColumns: Int {

        switch family {

        case .systemExtraLargePortrait:
            return 6

        case .systemExtraLarge:
            return 5

        case .systemLarge:
            return 4

        case .systemMedium:
            return 4

        default:
            return 2
        }
    }

    private var maximumRows: Int {

        switch family {

        case .systemExtraLargePortrait:
            return 8

        case .systemExtraLarge:
            return 5

        case .systemLarge:
            return 5

        case .systemMedium:
            return 2

        default:
            return 2
        }
    }

    // MARK: Selected Layout

    private var columnCount: Int {

        let defaultColumns: Int

        switch family {

        case .systemExtraLargePortrait:
            defaultColumns = 6

        case .systemExtraLarge:
            defaultColumns = 6

        case .systemLarge:
            defaultColumns = 4

        case .systemMedium:
            defaultColumns = 4

        case .systemSmall:
            defaultColumns = 4

        default:
            defaultColumns = 0
        }

        let selectedColumns =
            configuration.columns > 0
            ? configuration.columns
            : defaultColumns

        return min(
            max(selectedColumns, 1),
            maximumColumns
        )
    }

    private var rowCount: Int {

        let defaultRows: Int

        switch family {

        case .systemExtraLargePortrait:
            defaultRows = 8

        case .systemExtraLarge:
            defaultRows = 5

        case .systemLarge:
            defaultRows = 5

        case .systemMedium:
            defaultRows = 2

        case .systemSmall:
            defaultRows = 2

        default:
            defaultRows = 0
        }

        let selectedRows =
            configuration.rows > 0
            ? configuration.rows
            : defaultRows

        return min(
            max(selectedRows, 1),
            maximumRows
        )
    }

    private var maxCount: Int {
        columnCount * rowCount
    }

    private var columns: [GridItem] {

        Array(
            repeating: GridItem(
                .flexible(),
                spacing: 6
            ),
            count: columnCount
        )
    }

    // MARK: Appearance

    private var iconSize: CGFloat {

        switch family {

        case .systemExtraLarge,
             .systemExtraLargePortrait:
            return 40

        default:
            return 40
        }
    }

    private var gridSpacing: CGFloat {

        switch family {

        case .systemExtraLarge,
             .systemExtraLargePortrait:
            return 10

        default:
            return 8
        }
    }

    // MARK: Quiz Appearance

    @ViewBuilder
    private func quizIcon(
        _ quiz: SharedQuizInfo
    ) -> some View {

        ZStack {

            if widgetRenderingMode == .fullColor {

                RoundedRectangle(
                    cornerRadius: 12
                )
                .fill(
                    widgetGradient(
                        colorIndex: quiz.colorIndex,
                        secondaryColorIndex:
                            quiz.secondaryColorIndex
                    )
                )

            }

            if #available(iOS 27.0, *) {
                Image(
                    systemName:
                        widgetSymbol(
                            for: quiz.symbolIndex
                        )
                )
                .foregroundStyle(
                    widgetRenderingMode == .fullColor
                    ? .white
                    : widgetColor(
                        for: quiz.colorIndex
                    )
                )
                .font(
                    family ==
                        .systemExtraLarge ||
                    family ==
                        .systemExtraLargePortrait
                    ? .body
                    : .caption
                )
            } else {
                Image(
                    systemName:
                        widgetSymbol(
                            for: quiz.symbolIndex
                        )
                )
                .foregroundStyle(
                    widgetRenderingMode == .fullColor
                    ? .white
                    : widgetColor(
                        for: quiz.colorIndex
                    )
                )
                .font(
                    family ==
                        .systemExtraLarge
                    ? .body
                    : .caption
                )
            }
        }
        .frame(
            width: iconSize,
            height: iconSize
        )
    }

    // MARK: Body

    var body: some View {

        let quizzes = Array(
            entry.data.quizzes.prefix(maxCount)
        )

        VStack(
            alignment: .leading,
            spacing: 8
        ) {

            if quizzes.isEmpty {

                Spacer()

                Text("No quizzes yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Spacer()

            } else {

                LazyVGrid(
                    columns: columns,
                    spacing: gridSpacing
                ) {

                    ForEach(quizzes) { quiz in

                        if let url = URL(
                            string:
                                "shoquiz://quiz/\(quiz.fileName)"
                        ) {

                            Link(destination: url) {

                                VStack(spacing: 4) {

                                    quizIcon(quiz)

                                    Text(
                                        quiz.displayName
                                    )
                                    .font(.caption2)
                                    .lineLimit(1)
                                    .foregroundStyle(
                                        .primary
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
        .padding()
    }
}

// MARK: - Quick Launch Widget

struct QuickLaunchWidget: Widget {

    let kind: String =
        "QuickLaunchWidget"

    private var supportedWidgetFamilies: [WidgetFamily] {

        if #available(iOS 27.0, *) {

            return [
                .systemSmall,
                .systemMedium,
                .systemLarge,
                .systemExtraLarge,
                .systemExtraLargePortrait
            ]

        } else {

            return [
                .systemSmall,
                .systemMedium,
                .systemLarge,
                .systemExtraLarge
            ]
        }
    }

    var body: some WidgetConfiguration {

        AppIntentConfiguration(
            kind: kind,
            intent: QuickLaunchConfiguration.self,
            provider: ShoquizProvider()
        ) { entry in

            QuickLaunchEntryView(
                entry: entry
            )
            .containerBackground(
                .fill.tertiary,
                for: .widget
            )
        }
        .configurationDisplayName(
            "Quick Launch"
        )
        .description(
            "Jump straight into a quiz."
        )
        .supportedFamilies(
            supportedWidgetFamilies
        )
    }
}

// MARK: - XP Ring Widget

struct XPWidgetRing: View {

    let quizPoints: Int

    private var level: Int {
        (quizPoints / 1000) + 1
    }

    private var progress: Double {
        Double(quizPoints % 1000) / 1000
    }

    var body: some View {

        ZStack {

            Circle()
                .stroke(
                    Color.gray.opacity(0.25),
                    lineWidth: 12
                )

            Circle()
                .trim(
                    from: 0,
                    to: progress
                )
                .stroke(
                    AngularGradient(
                        gradient: Gradient(
                            colors: [
                                .orange,
                                .yellow,
                                .pink,
                                .orange
                            ]
                        ),
                        center: .center,
                        startAngle: .degrees(0),
                        endAngle: .degrees(360)
                    ),
                    style: StrokeStyle(
                        lineWidth: 12,
                        lineCap: .round
                    )
                )
                .rotationEffect(
                    .degrees(-90)
                )

            VStack(spacing: 0) {

                Text("Lv \(level)")
                    .font(.headline)

                Text("\(quizPoints) QP")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(12)
    }
}

struct XPEntryView: View {

    let entry: ShoquizEntry

    var body: some View {

        XPWidgetRing(
            quizPoints:
                entry.data.quizPoints
        )
    }
}

// MARK: - XP Widget

struct XPWidget: Widget {

    let kind: String =
        "XPWidget"

    var body: some WidgetConfiguration {

        StaticConfiguration(
            kind: kind,
            provider: XPProvider()
        ) { entry in

            XPEntryView(
                entry: entry
            )
            .containerBackground(
                .fill.tertiary,
                for: .widget
            )
        }
        .configurationDisplayName(
            "XP Ring"
        )
        .description(
            "See your quiz points and level at a glance."
        )
        .supportedFamilies(
            [.systemSmall]
        )
    }
}

// MARK: - Upcoming Exams Entry

struct UpcomingExamsEntry: TimelineEntry {

    let date: Date
    let exams: [SharedExam]
}

// MARK: - Upcoming Exams Provider

struct UpcomingExamsProvider: TimelineProvider {

    func placeholder(
        in context: Context
    ) -> UpcomingExamsEntry {

        UpcomingExamsEntry(
            date: Date(),
            exams: [
                SharedExam(
                    id: UUID(),
                    title: "Mathematics",
                    examDate: Calendar.current.date(
                        byAdding: .day,
                        value: 2,
                        to: Date()
                    ) ?? Date(),
                    quizFileName: "Math Quiz"
                ),

                SharedExam(
                    id: UUID(),
                    title: "Science",
                    examDate: Calendar.current.date(
                        byAdding: .day,
                        value: 5,
                        to: Date()
                    ) ?? Date(),
                    quizFileName: "Science Quiz"
                )
            ]
        )
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (
            UpcomingExamsEntry
        ) -> Void
    ) {

        completion(
            UpcomingExamsEntry(
                date: Date(),
                exams: WidgetSharedStore.loadExams()
            )
        )
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (
            Timeline<UpcomingExamsEntry>
        ) -> Void
    ) {

        let now = Date()

        let exams = WidgetSharedStore
            .loadExams()
            .filter {
                $0.examDate >= now
            }
            .sorted {
                $0.examDate < $1.examDate
            }

        let entry = UpcomingExamsEntry(
            date: now,
            exams: exams
        )

        let nextRefresh =
            exams.first?.examDate
            ?? Calendar.current.date(
                byAdding: .hour,
                value: 1,
                to: now
            )
            ?? now.addingTimeInterval(3600)

        completion(
            Timeline(
                entries: [entry],
                policy: .after(nextRefresh)
            )
        )
    }
}

// MARK: - Upcoming Exams Entry View

struct UpcomingExamsEntryView: View {

    @Environment(\.widgetFamily)
    private var family

    @Environment(\.widgetRenderingMode)
    private var widgetRenderingMode

    let entry: UpcomingExamsEntry

    private var maximumExams: Int {

        switch family {

        case .systemSmall:
            return 2

        case .systemMedium:
            return 3

        case .systemLarge:
            return 5

        case .systemExtraLarge,
             .systemExtraLargePortrait:
            return 8

        default:
            return 3
        }
    }

    private var upcomingExams: [SharedExam] {

        Array(
            entry.exams
                .filter {
                    $0.examDate >= Date()
                }
                .sorted {
                    $0.examDate < $1.examDate
                }
                .prefix(maximumExams)
        )
    }

    var body: some View {

        VStack(
            alignment: .leading,
            spacing: 10
        ) {

            HStack {

                Label(
                    "Upcoming Exams",
                    systemImage: "calendar.badge.clock"
                )
                .font(.headline)

                Spacer()
            }

            if upcomingExams.isEmpty {

                Spacer()

                VStack(spacing: 6) {

                    Image(
                        systemName:
                            "checkmark.circle"
                    )
                    .font(.title2)
                    .foregroundStyle(.secondary)

                    Text("No upcoming exams")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(
                    maxWidth: .infinity
                )

                Spacer()

            } else {

                ForEach(upcomingExams) { exam in

                    examRow(exam)
                }

                Spacer(minLength: 0)
            }
        }
        .padding()
    }

    // MARK: Exam Row

    @ViewBuilder
    private func examRow(
        _ exam: SharedExam
    ) -> some View {

        HStack(spacing: 10) {

            ZStack {

                if widgetRenderingMode == .fullColor {

                    RoundedRectangle(
                        cornerRadius: 8
                    )
                    .fill(Color.accentColor)
                }

                Image(
                    systemName: "calendar"
                )
                .foregroundStyle(
                    widgetRenderingMode == .fullColor
                    ? .white
                    : Color.accentColor
                )
            }
            .frame(
                width: 38,
                height: 38
            )

            VStack(
                alignment: .leading,
                spacing: 2
            ) {

                Text(exam.title)
                    .font(
                        .subheadline.weight(
                            .semibold
                        )
                    )
                    .lineLimit(1)

                Text(
                    exam.examDate,
                    format: .dateTime
                        .month(.abbreviated)
                        .day()
                        .year()
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                Text(
                    countdownText(
                        until: exam.examDate
                    )
                )
                .font(
                    .caption2.weight(
                        .medium
                    )
                )
                .foregroundStyle(Color.accentColor)
            }

            Spacer()
        }
    }

    // MARK: Countdown

    private func countdownText(
        until date: Date
    ) -> String {

        let calendar = Calendar.current

        let components =
            calendar.dateComponents(
                [.day],
                from: calendar.startOfDay(
                    for: Date()
                ),
                to: calendar.startOfDay(
                    for: date
                )
            )

        let days = components.day ?? 0

        switch days {

        case 0:
            return "Today"

        case 1:
            return "Tomorrow"

        default:
            return "In \(days) days"
        }
    }
}

// MARK: - Upcoming Exams Widget

struct UpcomingExamsWidget: Widget {

    let kind: String =
        "UpcomingExamsWidget"

    private var supportedWidgetFamiliesExams: [WidgetFamily] {

        if #available(iOS 27.0, *) {

            return [
                .systemMedium,
                .systemLarge,
                .systemExtraLarge,
                .systemExtraLargePortrait
            ]

        } else {

            return [
                .systemMedium,
                .systemLarge,
                .systemExtraLarge
            ]
        }
    }

    var body: some WidgetConfiguration {

        StaticConfiguration(
            kind: kind,
            provider: UpcomingExamsProvider()
        ) { entry in

            UpcomingExamsEntryView(
                entry: entry
            )
            .containerBackground(
                .fill.tertiary,
                for: .widget
            )
        }
        .configurationDisplayName(
            "Upcoming Exams"
        )
        .description(
            "See your upcoming exams and how long until they happen."
        )
        .supportedFamilies(
            supportedWidgetFamiliesExams
        )
    }
}

// MARK: - Bundle

@main
struct ShoquizWidgetsBundle: WidgetBundle {

    var body: some Widget {

        QuickLaunchWidget()
        XPWidget()
        UpcomingExamsWidget()
    }
}
