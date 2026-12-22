//
//  PlannerView.swift
//  PlannerView
//
//  Created by kat on 8/20/26.
//
import SwiftUI
import WidgetKit
import Combine

struct PlannerView: View {
    @ObservedObject var vm: ShoquizViewModel
    @StateObject private var plannerVM = ExamPlannerViewModel()
    @State private var examEditor: ExamEditor?
    @State private var examPendingDelete: Exam? = nil
    @ObservedObject private var store = StoreManager.shared
    @ObservedObject private var srs = SRSStore.shared
    @AppStorage("debugFakeMembership") private var debugFakeMembership: Bool = false

    private var hasPlus: Bool {
        #if targetEnvironment(macCatalyst)
        return true
        #else
        if #available(iOS 16.0, *) {
            return store.isPlus || debugFakeMembership
        } else {
            return true   // matches isEffectivelyPlus for iOS 15
        }
        #endif
    }

    // MARK: - Derived data

    private func daysLeft(_ exam: Exam) -> Int {
        let cal = Calendar.current
        return cal.dateComponents(
            [.day],
            from: cal.startOfDay(for: Date()),
            to: cal.startOfDay(for: exam.examDate)
        ).day ?? 0
    }

    private var upcoming: [Exam] {
        plannerVM.exams
            .filter { daysLeft($0) >= 0 }
            .sorted { $0.examDate < $1.examDate }
    }

    private var past: [Exam] {
        plannerVM.exams
            .filter { daysLeft($0) < 0 }
            .sorted { $0.examDate > $1.examDate }
    }

    private var enabledFiles: [String] {
        Set(
            upcoming
                .compactMap { $0.quizFileName }
                .filter { !$0.isEmpty && srs.isEnabled($0) }
        ).sorted()
    }

    private var totalDue: Int {
        enabledFiles.reduce(0) { $0 + srs.dueKeys(deck: $1).count }
    }

    private var overallMasteredPercent: Int? {
        var mastered = 0, total = 0
        for f in enabledFiles {
            if let s = srs.stats(deck: f) {
                mastered += s.mastered
                total += s.total
            }
        }
        guard total > 0 else { return nil }
        return Int((Double(mastered) / Double(total) * 100).rounded())
    }

    // MARK: - Sync / delete

    private func syncExamsToWidget() {
        var earliest: [String: Date] = [:]
        for exam in plannerVM.exams {
            guard let f = exam.quizFileName, !f.isEmpty, exam.examDate > Date() else { continue }
            earliest[f] = min(earliest[f] ?? exam.examDate, exam.examDate)
        }
        for (f, date) in earliest { srs.setExamDate(f, date) }

        let sharedExams = plannerVM.exams.map { exam in
            SharedExam(
                id: exam.id,
                title: exam.title,
                examDate: exam.examDate,
                quizFileName: exam.quizFileName
            )
        }
        WidgetSharedStore.saveExams(sharedExams)
        WidgetCenter.shared.reloadTimelines(
            ofKind: "UpcomingExamsWidget"
        )
    }

    private func delete(_ exam: Exam) {
        let file = exam.quizFileName
        plannerVM.deleteExam(exam)

        // Last exam using this quiz? Stop scheduling, keep the progress.
        if let file, !file.isEmpty,
           !plannerVM.exams.contains(where: { $0.quizFileName == file }) {
            srs.disable(file)
        }
        syncExamsToWidget()
    }

    private func handleSavedExam(from previous: Exam?, to updated: Exam) {
        guard let oldFile = previous?.quizFileName,
              oldFile != updated.quizFileName,
              !oldFile.isEmpty,
              !plannerVM.exams.contains(where: { $0.quizFileName == oldFile })
        else { return }

        srs.disable(oldFile)
    }

    // MARK: - Body

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    plannerContent
                        .navigationTitle("Planner")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                addButton
                            }
                        }
                        .sheet(item: $examEditor, onDismiss: syncExamsToWidget) { editor in
                            AddExamView(
                                vm: vm,
                                plannerVM: plannerVM,
                                exam: editor.exam,
                                onSave: { previous, updated in
                                    handleSavedExam(from: previous, to: updated)
                                }
                            )
                        }
                        .onAppear {
                            plannerVM.requestNotificationPermission()
                            syncExamsToWidget()
                        }
                }
            } else {
                NavigationView {
                    plannerContent
                        .navigationTitle("Planner")
                        .navigationBarItems(
                            trailing: addButton
                        )
                        .sheet(item: $examEditor, onDismiss: syncExamsToWidget) { editor in
                            AddExamView(
                                vm: vm,
                                plannerVM: plannerVM,
                                exam: editor.exam,
                                onSave: { previous, updated in
                                    handleSavedExam(from: previous, to: updated)
                                }
                            )
                        }
                        .onAppear {
                            plannerVM.requestNotificationPermission()
                            syncExamsToWidget()
                        }
                }
                .navigationViewStyle(.stack)
            }
        }
        .alert(
            "Delete exam?",
            isPresented: Binding(
                get: { examPendingDelete != nil },
                set: { if !$0 { examPendingDelete = nil } }
            ),
            presenting: examPendingDelete
        ) { exam in
            Button("Delete", role: .destructive) { delete(exam) }
            Button("Cancel", role: .cancel) { }
        } message: { exam in
            Text("\"\(exam.title)\" and its reminders will be removed. Your spaced repetition progress is kept.")
        }
    }

    // MARK: - Content

    @ViewBuilder
    private var plannerContent: some View {
        if plannerVM.exams.isEmpty {
            if #available(iOS 17.0, *) {
                ContentUnavailableView {
                    Label(
                        "No Exams Yet",
                        systemImage: "calendar.badge.clock"
                    )
                } description: {
                    Text(
                        "Add an upcoming exam to get daily study reminders."
                    )
                } actions: {
                    Button("Add Exam") { examEditor = .add }
                        .classicButtonTone(.success)
                        .buttonStyle(.borderedProminent)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 50))
                        .foregroundStyle(.secondary)
                    Text("No Exams Yet")
                        .font(.title2.bold())
                    Text(
                        "Add an upcoming exam to get daily study reminders."
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    Button("Add Exam") {
                        examEditor = .add
                    }
                    .classicButtonTone(.success)
                    .padding(.top, 8)
                }
                .frame(
                    maxWidth: .infinity,
                    maxHeight: .infinity
                )
                .padding()
            }
        } else {
            List {
                if !upcoming.isEmpty {
                    Section {
                        summaryHeader
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }

                    Section("Upcoming") {
                        ForEach(upcoming) { exam in
                            swipeableRow(exam)
                        }
                    }
                }

                if !past.isEmpty {
                    Section("Past") {
                        ForEach(past) { exam in
                            swipeableRow(exam)
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
        }
    }

    private func swipeableRow(_ exam: Exam) -> some View {
        examRow(exam)
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button {
                    examEditor = .edit(exam)
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                .tint(.blue)

                Button(role: .destructive) {
                    examPendingDelete = exam
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
    }

    private var addButton: some View {
        Button {
            examEditor = .add
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Add Exam")
    }

    // MARK: - Summary header

    @ViewBuilder
    private var summaryHeader: some View {
        if let next = upcoming.first {
            let d = daysLeft(next)
            HStack(spacing: 8) {
                statTile(
                    d == 0 ? "Today" : (d == 1 ? "Tomorrow" : "\(d) days"),
                    "Next exam"
                )
                if !enabledFiles.isEmpty {
                    statTile("\(totalDue)", "Cards due")
                    if let pct = overallMasteredPercent {
                        statTile("\(pct)%", "Mastered")
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 12)
        )
    }

    // MARK: - Exam row

    @ViewBuilder
    private func examRow(_ exam: Exam) -> some View {
        let days = daysLeft(exam)
        let file = exam.quizFileName ?? ""

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exam.title)
                        .font(.headline)
                    Text(
                        exam.examDate.formatted(
                            date: .abbreviated,
                            time: .omitted
                        )
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                countdownBadge(days)
            }

            HStack(spacing: 12) {
                if !file.isEmpty {
                    Label(
                        URL(fileURLWithPath: file)
                            .deletingPathExtension()
                            .lastPathComponent,
                        systemImage: "doc.text"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                if exam.remindersEnabled && days >= 0 {
                    Label("Reminders on", systemImage: "bell.fill")
                        .font(.caption)
                        .foregroundColor(.accentColor)
                }
            }

            if hasPlus, !file.isEmpty {
                srsSection(exam, file: file, isPast: days < 0)
            }
        }
        .padding(.vertical, 6)
        .opacity(days < 0 ? 0.6 : 1)
    }

    private func countdownBadge(_ days: Int) -> some View {
        let text: String
        let color: Color
        switch days {
        case ..<0:    text = "Passed";          color = .secondary
        case 0:       text = "Today";           color = .red
        case 1:       text = "Tomorrow";        color = .red
        case 2...7:   text = "\(days) days";    color = .orange
        default:      text = "\(days) days";    color = .accentColor
        }
        return Text(text)
            .font(.caption.bold())
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(color.opacity(0.15), in: Capsule())
    }

    // MARK: - Spaced repetition

    @ViewBuilder
    private func srsSection(_ exam: Exam, file: String, isPast: Bool) -> some View {
        let enabled = srs.isEnabled(file)

        if enabled || !isPast {
            Divider()
        }

        if enabled, let s = srs.stats(deck: file) {
            if s.total == 0 {
                Text("Open this quiz once to start tracking your progress.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                statsBlock(s)
            }

            if !isPast {
                let due = srs.dueKeys(deck: file)

                Button {
                    startReview(file, keys: due)
                } label: {
                    Label(
                        due.isEmpty ? "Nothing due today" : "Review \(due.count) due",
                        systemImage: "brain.head.profile"
                    )
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(due.isEmpty)

                Stepper(
                    "New cards per day: \(srs.newPerDay(file))",
                    value: Binding(
                        get: { srs.newPerDay(file) },
                        set: { srs.setNewPerDay(file, $0) }
                    ),
                    in: 5...50,
                    step: 5
                )
                .font(.subheadline)
            }
        }

        if !isPast {
            VStack(alignment: .leading, spacing: 2) {
                Toggle(
                    "Spaced repetition",
                    isOn: srsBinding(file, examDate: exam.examDate)
                )
                .font(.subheadline)

                if !enabled {
                    Text("Reviews space out over time and finish the day before your exam.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func statsBlock(_ s: SRSStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                statTile("\(s.dueNow)", "Due today")
                statTile(
                    s.accuracy.map { "\(Int(($0 * 100).rounded()))%" } ?? "—",
                    "Accuracy"
                )
                statTile("\(s.masteredPercent)%", "Mastered")
            }

            SRSProgressBar(stats: s)

            HStack(spacing: 12) {
                legendItem(.green, "\(s.mastered) mastered")
                legendItem(.orange, "\(s.learning) learning")
                legendItem(Color.secondary.opacity(0.4), "\(s.new) new")
            }
        }
    }

    private func legendItem(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private func srsBinding(_ file: String, examDate: Date) -> Binding<Bool> {
        Binding(
            get: { srs.isEnabled(file) },
            set: { on in
                srs.setEnabled(file, on, examDate: examDate)
                if on { srs.noteKeys(deck: file, keys: quizKeys(for: file)) }
            }
        )
    }

    private func quizKeys(for fileName: String) -> [String] {
        guard let url = vm.files.first(where: { $0.lastPathComponent == fileName }),
              let raw = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(ShoquizData.self, from: raw)
        else { return [] }
        return Array((decoded.questions ?? [:]).keys)
    }

    private func startReview(_ file: String, keys: [String]) {
        NotificationCenter.default.post(
            name: .shoquizOpenFile,
            object: nil,
            userInfo: ["fileName": file, "dueKeys": keys]
        )
    }
}

private enum ExamEditor: Identifiable {
    case add
    case edit(Exam)

    var id: String {
        switch self {
        case .add:
            return "add"
        case .edit(let exam):
            return "edit-\(exam.id.uuidString)"
        }
    }

    var exam: Exam? {
        guard case .edit(let exam) = self else { return nil }
        return exam
    }
}

// MARK: - Progress bar

struct SRSProgressBar: View {
    let stats: SRSStats

    var body: some View {
        GeometryReader { geo in
            let total = CGFloat(max(1, stats.total))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.secondary.opacity(0.2))
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color.green)
                        .frame(width: geo.size.width * CGFloat(stats.mastered) / total)
                    Rectangle()
                        .fill(Color.orange)
                        .frame(width: geo.size.width * CGFloat(stats.learning) / total)
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 8)
    }
}

// MARK: - Add Exam

struct AddExamView: View {
    @ObservedObject var vm: ShoquizViewModel
    @ObservedObject var plannerVM: ExamPlannerViewModel
    private let existingExam: Exam?
    private let onSave: ((Exam?, Exam) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var title: String = ""
    @State private var examDate: Date =
        Date().addingTimeInterval(86400)
    @State private var selectedFileName: String? = nil
    @State private var notificationTime: Date =
        Calendar.current.date(
            bySettingHour: 18,
            minute: 0,
            second: 0,
            of: Date()
        ) ?? Date()
    @State private var remindersEnabled: Bool = true
    @State private var addToCalendar: Bool = true

    init(
        vm: ShoquizViewModel,
        plannerVM: ExamPlannerViewModel,
        exam: Exam? = nil,
        onSave: ((Exam?, Exam) -> Void)? = nil
    ) {
        self.vm = vm
        self.plannerVM = plannerVM
        existingExam = exam
        self.onSave = onSave

        _title = State(initialValue: exam?.title ?? "")
        _examDate = State(initialValue: exam?.examDate ?? Date().addingTimeInterval(86400))
        _selectedFileName = State(initialValue: exam?.quizFileName)
        _notificationTime = State(
            initialValue: Calendar.current.date(
                bySettingHour: exam?.notificationHour ?? 18,
                minute: exam?.notificationMinute ?? 0,
                second: 0,
                of: Date()
            ) ?? Date()
        )
        _remindersEnabled = State(initialValue: exam?.remindersEnabled ?? true)
        _addToCalendar = State(initialValue: exam?.addedToCalendar ?? true)
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    formContent
                        .navigationTitle(existingExam == nil ? "New Exam" : "Edit Exam")
                        .toolbar {
                            toolbarContent
                        }
                }
            } else {
                NavigationView {
                    formContent
                        .navigationTitle(existingExam == nil ? "New Exam" : "Edit Exam")
                        .navigationBarItems(
                            leading: cancelButton,
                            trailing: saveButton
                        )
                }
                .navigationViewStyle(.stack)
            }
        }
    }

    private var formContent: some View {
        Form {
            Section("Exam") {
                TextField(
                    "Exam title",
                    text: $title
                )
                DatePicker(
                    "Exam date",
                    selection: $examDate,
                    displayedComponents: [.date]
                )
            }
            Section("Quiz File") {
                Picker(
                    "Associate quiz file",
                    selection: $selectedFileName
                ) {
                    Text("None")
                        .tag(String?.none)
                    ForEach(
                        vm.files,
                        id: \.self
                    ) { file in
                        Text(
                            file
                                .deletingPathExtension()
                                .lastPathComponent
                        )
                        .tag(
                            Optional(
                                file.lastPathComponent
                            )
                        )
                    }
                }
            }
            Section("Reminders") {
                Toggle(
                    "Daily study reminders",
                    isOn: $remindersEnabled
                )
                if remindersEnabled {
                    DatePicker(
                        "Reminder time",
                        selection: $notificationTime,
                        displayedComponents: [
                            .hourAndMinute
                        ]
                    )
                }
            }
            Section("Calendar") {
                Toggle(
                    "Add to Calendar",
                    isOn: $addToCalendar
                )
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(
            placement: .cancellationAction
        ) {
            cancelButton
        }
        ToolbarItem(
            placement: .confirmationAction
        ) {
            saveButton
        }
    }

    private var cancelButton: some View {
        Button("Cancel") {
            dismiss()
        }
        .classicButtonTone(.secondary)
    }

    private var saveButton: some View {
        Button("Save") {
            save()
        }
        .disabled(
            title
                .trimmingCharacters(
                    in: .whitespaces
                )
                .isEmpty
        )
        .classicButtonTone(.success)
    }

    private func save() {
        let components =
            Calendar.current.dateComponents(
                [.hour, .minute],
                from: notificationTime
            )
        let exam = Exam(
            id: existingExam?.id ?? UUID(),
            title: title,
            examDate: examDate,
            quizFileName: selectedFileName,
            notificationHour: components.hour ?? 18,
            notificationMinute: components.minute ?? 0,
            remindersEnabled: remindersEnabled,
            addedToCalendar: addToCalendar,
            calendarEventID: existingExam?.calendarEventID
        )
        if existingExam != nil {
            plannerVM.updateExam(exam)
        } else {
            plannerVM.addExam(exam, addToCalendar: addToCalendar)
        }
        onSave?(existingExam, exam)
        dismiss()
    }
}
