//
//  QuizTag.swift
//  QuizTag
//
//  Created by kat on 9/17/26.
//
//


import SwiftUI

// MARK: - Tag Model

struct QuizTag: Identifiable, Codable, Equatable, Hashable {
    let id: UUID
    var name: String
    var colorIndex: Int

    init(id: UUID = UUID(), name: String, colorIndex: Int) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
    }
}

// MARK: - Tag Color Palette

enum QuizTagPalette {
    static let colors: [Color] = [
        .red, .orange, .yellow, .green, .mint,
        .teal, .cyan, .blue, .indigo, .purple,
        .pink, .brown, .gray
    ]

    static func color(for index: Int) -> Color {
        guard colors.indices.contains(index) else { return .gray }
        return colors[index]
    }
}

// MARK: - Tag Store (UserDefaults-backed, same pattern as RecentlyDeletedStore)

enum QuizTagStore {

    private static let allTagsKey = "quizTags.allTags"
    private static let fileAssignmentsKey = "quizTags.fileAssignments"

    // MARK: All tags

    static func allTags() -> [QuizTag] {
        guard
            let data = UserDefaults.standard.data(forKey: allTagsKey),
            let decoded = try? JSONDecoder().decode([QuizTag].self, from: data)
        else { return [] }
        return decoded.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func saveAllTags(_ tags: [QuizTag]) {
        guard let encoded = try? JSONEncoder().encode(tags) else { return }
        UserDefaults.standard.set(encoded, forKey: allTagsKey)
    }

    @discardableResult
    static func createTag(name: String, colorIndex: Int? = nil) -> QuizTag {
        var tags = allTags()

        let usedColors = Set(tags.map(\.colorIndex))
        let pickedColor = colorIndex
            ?? (0..<QuizTagPalette.colors.count).first(where: { !usedColors.contains($0) })
            ?? Int.random(in: 0..<QuizTagPalette.colors.count)

        let tag = QuizTag(name: name, colorIndex: pickedColor)
        tags.append(tag)
        saveAllTags(tags)
        return tag
    }

    static func renameTag(_ tag: QuizTag, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var tags = allTags()
        guard let index = tags.firstIndex(where: { $0.id == tag.id }) else { return }
        tags[index].name = trimmed
        saveAllTags(tags)
    }

    static func setColor(_ colorIndex: Int, for tag: QuizTag) {
        var tags = allTags()
        guard let index = tags.firstIndex(where: { $0.id == tag.id }) else { return }
        tags[index].colorIndex = colorIndex
        saveAllTags(tags)
    }

    static func deleteTag(_ tag: QuizTag) {
        var tags = allTags()
        tags.removeAll { $0.id == tag.id }
        saveAllTags(tags)

        var assignments = allAssignments()
        for key in assignments.keys {
            assignments[key]?.removeAll { $0 == tag.id }
        }
        saveAssignments(assignments)
    }

    // MARK: Per-file assignments (keyed by file name, like the existing color/symbol keys)

    private static func allAssignments() -> [String: [UUID]] {
        guard
            let data = UserDefaults.standard.data(forKey: fileAssignmentsKey),
            let decoded = try? JSONDecoder().decode([String: [UUID]].self, from: data)
        else { return [:] }
        return decoded
    }

    private static func saveAssignments(_ assignments: [String: [UUID]]) {
        guard let encoded = try? JSONEncoder().encode(assignments) else { return }
        UserDefaults.standard.set(encoded, forKey: fileAssignmentsKey)
    }

    static func tagIDs(for file: URL) -> [UUID] {
        allAssignments()[file.lastPathComponent] ?? []
    }

    static func tags(for file: URL) -> [QuizTag] {
        let ids = Set(tagIDs(for: file))
        guard !ids.isEmpty else { return [] }
        return allTags().filter { ids.contains($0.id) }
    }

    static func setTags(_ tags: [QuizTag], for file: URL) {
        var assignments = allAssignments()
        assignments[file.lastPathComponent] = tags.map(\.id)
        saveAssignments(assignments)
    }

    static func removeAllTags(for file: URL) {
        var assignments = allAssignments()
        assignments.removeValue(forKey: file.lastPathComponent)
        saveAssignments(assignments)
    }

    static func files(taggedWith tag: QuizTag, from files: [URL]) -> [URL] {
        files.filter { tagIDs(for: $0).contains(tag.id) }
    }
}

// MARK: - Tag Chip

struct TagChipView: View {
    let tag: QuizTag
    var isSelected: Bool = false

    var body: some View {
        Text(tag.name)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(
                    isSelected
                        ? QuizTagPalette.color(for: tag.colorIndex)
                        : QuizTagPalette.color(for: tag.colorIndex).opacity(0.18)
                )
            )
            .foregroundStyle(isSelected ? .white : QuizTagPalette.color(for: tag.colorIndex))
    }
}

/// Small, read-only row of tags shown under a file's name on cards/rows.
struct TagChipsRow: View {
    let tags: [QuizTag]
    var maxVisible: Int = 3

    var body: some View {
        if !tags.isEmpty {
            HStack(spacing: 4) {
                ForEach(tags.prefix(maxVisible)) { tag in
                    TagChipView(tag: tag)
                }
                if tags.count > maxVisible {
                    Text("+\(tags.count - maxVisible)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}


// MARK: - Scroll Offset Tracking (for collapsing the tag filter bar)

struct ScrollOffsetPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

// MARK: - Filter Bar (horizontal scroll of tags at the top of the Library)

struct TagFilterBar: View {
    let tags: [QuizTag]
    @Binding var selected: QuizTag?
    var collapsed: Bool = false

    var body: some View {
        if !tags.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if #available(iOS 26.0, *) {
                        Button {
                            withAnimation { selected = nil }
                        } label: {
                            Text("All")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .foregroundStyle(selected == nil ? .white : .primary)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(selected == nil ? Color.accentColor : Color.secondary)
                    } else {
                        Button {
                            withAnimation { selected = nil }
                        } label: {
                            Text("All")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(
                                        selected == nil ? Color.accentColor : Color.secondary.opacity(0.15)
                                    )
                                )
                                .foregroundStyle(selected == nil ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }

                    ForEach(tags) { tag in
                        if #available(iOS 26.0, *) {
                            Button {
                                withAnimation {
                                    selected = (selected?.id == tag.id) ? nil : tag
                                }
                            } label: {
                                TagChipLabel(tag: tag, isSelected: selected?.id == tag.id)
                            }
                            .buttonStyle(.glass)
                            .tint(QuizTagPalette.color(for: tag.colorIndex))
                        } else {
                            Button {
                                withAnimation {
                                    selected = (selected?.id == tag.id) ? nil : tag
                                }
                            } label: {
                                TagChipView(tag: tag, isSelected: selected?.id == tag.id)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 8)
            .background(ProgressiveBlurView())
            .frame(height: collapsed ? 0 : nil)
            .opacity(collapsed ? 0 : 1)
            .clipped()
        }
    }
}
                

/// Plain text label with no background — used inside `.glass`/`.glassProminent`
/// buttons, where the tint comes from `.tint(...)` on the glass itself rather
/// than a filled capsule.
struct TagChipLabel: View {
    let tag: QuizTag
    var isSelected: Bool = false

    var body: some View {
        Text(tag.name)
            .font(.caption2.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .foregroundStyle(isSelected ? .white : QuizTagPalette.color(for: tag.colorIndex))
    }
}


// MARK: - Tag Picker (assign tags to one file)

struct TagPickerView: View {
    let file: URL
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var allTags: [QuizTag]
    @State private var assigned: Set<UUID>
    @State private var newTagName: String = ""

    init(file: URL, onChange: @escaping () -> Void) {
        self.file = file
        self.onChange = onChange
        _allTags = State(initialValue: QuizTagStore.allTags())
        _assigned = State(initialValue: Set(QuizTagStore.tagIDs(for: file)))
    }

    var body: some View {
        TagNavigationContainer {
            Form {
                Section("Tags") {
                    if allTags.isEmpty {
                        Text("No tags yet. Create one below.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(allTags) { tag in
                            Button {
                                toggle(tag)
                            } label: {
                                HStack {
                                    Circle()
                                        .fill(QuizTagPalette.color(for: tag.colorIndex))
                                        .frame(width: 14, height: 14)
                                    Text(tag.name)
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if assigned.contains(tag.id) {
                                        Image(systemName: "checkmark")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                }
                            }
                        }
                    }
                }

                Section("New Tag") {
                    HStack {
                        TextField("Tag name", text: $newTagName)
                        Button("Add") {
                            addNewTag()
                        }
                        .disabled(newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .navigationTitle("Edit Tags")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        commit()
                        dismiss()
                    }
                }
            }
        }
    }

    private func toggle(_ tag: QuizTag) {
        if assigned.contains(tag.id) {
            assigned.remove(tag.id)
        } else {
            assigned.insert(tag.id)
        }
    }

    private func addNewTag() {
        let trimmed = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let tag = QuizTagStore.createTag(name: trimmed)
        allTags = QuizTagStore.allTags()
        assigned.insert(tag.id)
        newTagName = ""
    }

    private func commit() {
        let selectedTags = allTags.filter { assigned.contains($0.id) }
        QuizTagStore.setTags(selectedTags, for: file)
        onChange()
    }
}

// MARK: - Tag Manager (create / rename / recolor / delete all tags)

struct TagManagerView: View {
    let onChange: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var tags: [QuizTag] = QuizTagStore.allTags()
    @State private var newTagName: String = ""
    @State private var renameTarget: QuizTag?
    @State private var renameText: String = ""

    var body: some View {
        TagNavigationContainer {
            List {
                Section("Your Tags") {
                    if tags.isEmpty {
                        Text("No tags yet.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(tags) { tag in
                            HStack {
                                Circle()
                                    .fill(QuizTagPalette.color(for: tag.colorIndex))
                                    .frame(width: 16, height: 16)
                                    .onTapGesture {
                                        cycleColor(for: tag)
                                    }

                                Text(tag.name)

                                Spacer()

                                Button {
                                    renameTarget = tag
                                    renameText = tag.name
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .onDelete(perform: delete)
                    }
                }

                Section("New Tag") {
                    HStack {
                        TextField("Tag name", text: $newTagName)
                        Button("Add") {
                            addTag()
                        }
                        .disabled(newTagName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section {
                    Text("Tap a tag's colored dot to cycle its color. Swipe a tag left to delete it everywhere.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Manage Tags")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .alert(
                "Rename Tag",
                isPresented: Binding(
                    get: { renameTarget != nil },
                    set: { if !$0 { renameTarget = nil } }
                )
            ) {
                TextField("Tag name", text: $renameText)
                Button("Cancel", role: .cancel) { renameTarget = nil }
                Button("Save") {
                    if let target = renameTarget {
                        QuizTagStore.renameTag(target, to: renameText)
                        reload()
                    }
                    renameTarget = nil
                }
            }
        }
    }

    private func reload() {
        tags = QuizTagStore.allTags()
        onChange()
    }

    private func addTag() {
        let trimmed = newTagName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        QuizTagStore.createTag(name: trimmed)
        newTagName = ""
        reload()
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            QuizTagStore.deleteTag(tags[index])
        }
        reload()
    }

    private func cycleColor(for tag: QuizTag) {
        let next = (tag.colorIndex + 1) % QuizTagPalette.colors.count
        QuizTagStore.setColor(next, for: tag)
        reload()
    }
}

// MARK: - iOS 15/16+ navigation bridge (mirrors the pattern already used elsewhere in the app)

struct TagNavigationContainer<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack { content() }
        } else {
            NavigationView { content() }
                .navigationViewStyle(.stack)
        }
    }
}


// MARK: - Progressive Blur

struct ProgressiveBlurView: View {
    var body: some View {
        ZStack {
            ForEach(0..<6, id: \.self) { i in
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .mask(bandMask(for: i))
                    .blur(radius: CGFloat(i) * 1.2)
            }
        }
        .allowsHitTesting(false)
    }

    private func bandMask(for index: Int) -> some View {
        let step = 1.0 / 6.0
        let start = Double(index) * step
        let end = min(start + step * 2, 1.0)

        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: start),
                .init(color: .black, location: end),
                .init(color: .clear, location: min(end + step, 1.0))
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}
