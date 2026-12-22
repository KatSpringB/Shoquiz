import SwiftUI
import UniformTypeIdentifiers

struct CustomQuestionFormatLibraryView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var formats: [CustomQuestionFormat]
    @State private var editingFormat: CustomQuestionFormat?

    @ViewBuilder
    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    libraryList
                        .navigationTitle("Question Formats")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarLeading) {
                                Button("Done") { dismiss() }
                            }
                            ToolbarItemGroup(placement: .navigationBarTrailing) {
                                EditButton()
                                addFormatButton
                            }
                        }
                }
            } else {
                VStack(spacing: 0) {
                    legacyHeader
                    libraryList
                }
            }
        }
        .sheet(item: $editingFormat) { format in
            CustomQuestionFormatEditorView(
                format: format,
                onSave: saveFormat,
                onCancel: { editingFormat = nil }
            )
        }
    }

    private var libraryList: some View {
        List {
            if formats.isEmpty {
                Section {
                    Button {
                        editingFormat = CustomQuestionFormat()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "slider.horizontal.3")
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("Create a question format")
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text("Save a layout and response style once, then reuse it in any quiz.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer(minLength: 4)

                            Image(systemName: "plus")
                                .font(.headline)
                                .foregroundStyle(.tint)
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the question format editor.")
                }
            }

            Section("Your formats") {
                ForEach(formats) { format in
                    Button {
                        editingFormat = format
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: format.responseMode == .typed ? "character.textbox" :
                                  format.responseMode == .choices ? "list.bullet" : "mappin.and.ellipse")
                                .font(.title3)
                                .foregroundStyle(.tint)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(format.name.isEmpty ? "Untitled Format" : format.name)
                                    .foregroundStyle(.primary)
                                Text(formatSummary(format))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: deleteFormats)
                .onMove(perform: moveFormats)
            }

            Section {
                Text("A quiz carries the formats it uses. Publishing to My Quiz Index also uploads each format so shared copies can use it.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var legacyHeader: some View {
        HStack(spacing: 12) {
            Button("Done") { dismiss() }
            Spacer(minLength: 4)
            Text("Question Formats")
                .font(.headline)
                .lineLimit(1)
            Spacer(minLength: 4)
            EditButton()
            addFormatButton
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(Color.secondary.opacity(0.06))
    }

    private var addFormatButton: some View {
        Button {
            editingFormat = CustomQuestionFormat()
        } label: {
            Image(systemName: "plus")
        }
        .accessibilityLabel("Add custom question format")
    }

    private func formatSummary(_ format: CustomQuestionFormat) -> String {
        if format.responseMode == .typed {
            return "\(format.responseMode.title) · \(format.matchingRule.title)"
        }
        return format.responseMode.title
    }

    private func saveFormat(_ format: CustomQuestionFormat) {
        if let index = formats.firstIndex(where: { $0.id == format.id }) {
            formats[index] = format
        } else {
            formats.append(format)
        }
        editingFormat = nil
    }

    private func deleteFormats(at offsets: IndexSet) {
        formats.remove(atOffsets: offsets)
    }

    private func moveFormats(from source: IndexSet, to destination: Int) {
        formats.move(fromOffsets: source, toOffset: destination)
    }
}

private enum CustomQuestionFormatEditorTab: String, CaseIterable, Identifiable {
    case layout
    case inputs

    var id: String { rawValue }
}

struct CustomQuestionFormatEditorView: View {
    @State private var format: CustomQuestionFormat
    @State private var selectedTab: CustomQuestionFormatEditorTab = .layout

    let onSave: (CustomQuestionFormat) -> Void
    let onCancel: () -> Void

    init(format: CustomQuestionFormat,
         onSave: @escaping (CustomQuestionFormat) -> Void,
         onCancel: @escaping () -> Void) {
        _format = State(initialValue: format)
        self.onSave = onSave
        self.onCancel = onCancel
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Button("Cancel", action: onCancel)
                    .modifier(LiquidGlassButtonStyleIfAvailable())
                Spacer(minLength: 0)
                Text(format.name.isEmpty ? "New Format" : format.name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
                if selectedTab == .layout {
                    EditButton()
                        .modifier(LiquidGlassButtonStyleIfAvailable())
                }
                Button("Save") { onSave(format) }
                    .disabled(!isValid)
                    .modifier(LiquidGlassButtonStyleIfAvailable())
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color.secondary.opacity(0.06))

            Form {
                Section("Format name") {
                    TextField("Name", text: $format.name)
                        .textInputAutocapitalization(.words)
                }

                Section {
                    Picker("Editor", selection: $selectedTab) {
                        Text("Layout").tag(CustomQuestionFormatEditorTab.layout)
                        Text("Inputs").tag(CustomQuestionFormatEditorTab.inputs)
                    }
                    .pickerStyle(.segmented)
                }

                if selectedTab == .layout {
                    layoutEditor
                } else {
                    inputEditor
                }
            }
        }
    }

    private var layoutEditor: some View {
        Group {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Drag question elements into the areas where they should appear.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    CustomQuestionFormatLayoutCanvas(layout: $format.layout)
                        .frame(minHeight: 270)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Question layout")
            }

            Section {
                ForEach($format.layout) { $element in
                    HStack(alignment: .center, spacing: 12) {
                        Image(systemName: element.kind.symbol)
                            .foregroundStyle(.tint)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(element.kind.title)
                                .foregroundStyle(.primary)
                            Text("Position: \(element.region.title)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        Picker("Position", selection: $element.region) {
                            ForEach(CustomQuestionLayoutRegion.allCases) { region in
                                Text(region.title).tag(region)
                            }
                        }
                        .pickerStyle(.menu)
                        .accessibilityLabel("Position for \(element.kind.title)")
                        .accessibilityHint("Moves this element to another area of the question layout.")
                    }
                    .padding(.vertical, 2)
                }
                .onDelete(perform: deleteLayoutElements)
                .onMove(perform: moveLayoutElements)

                Menu {
                    ForEach(availableLayoutItems) { item in
                        Button {
                            addLayoutItem(item)
                        } label: {
                            Label(item.title, systemImage: item.symbol)
                        }
                    }
                } label: {
                    Label("Add layout element", systemImage: "plus")
                }
                .disabled(availableLayoutItems.isEmpty)
            } header: {
                Text("Elements")
            } footer: {
                Text("Use the position menu to move an element without dragging. Reorder elements with Edit, or remove optional elements with a swipe.")
            }

            if format.layout.contains(where: { $0.kind == .instructions }) {
                Section("Instructions") {
                    TextEditor(text: $format.instructions)
                        .frame(minHeight: 72)
                        .accessibilityLabel("Instructions shown with this question format")
                }
            }
        }
    }

    @ViewBuilder
    private var inputEditor: some View {
        Section {
            Picker("Input type", selection: responseModeBinding) {
                ForEach(CustomQuestionResponseMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.menu)
        } header: {
            Text("Question input type")
        } footer: {
            Text("This sets which answer fields appear for each question in Quiz Maker.")
        }

        Section {
            inputPreview
        } header: {
            Text("Included inputs")
        } footer: {
            Text("Enter question-specific answers and items in Quiz Maker.")
        }

        switch format.responseMode {
        case .typed:
            Section("Answer checking") {
                Picker("Rule", selection: $format.matchingRule) {
                    ForEach(CustomQuestionMatchingRule.allCases) { rule in
                        Text(rule.title).tag(rule)
                    }
                }
                .pickerStyle(.menu)

                if format.matchingRule != .shoquizAI {
                    Toggle("Case sensitive", isOn: $format.caseSensitive)
                }

                Text(matchingRuleDescription)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .choices:
            Section {
                Text("Each question includes fields for its correct answer and wrong answers.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .positioning:
            Section {
                ForEach($format.targetPositions) { $position in
                    HStack {
                        TextField("Position name", text: $position.name)
                        if format.targetPositions.count > 2 {
                            Button(role: .destructive) {
                                format.targetPositions.removeAll { $0.id == position.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Remove position \(position.name)")
                        }
                    }
                }

                Button {
                    guard format.targetPositions.count < 8 else { return }
                    format.targetPositions.append(
                        CustomQuestionTargetPosition(name: "Position \(format.targetPositions.count + 1)")
                    )
                } label: {
                    Label("Add position", systemImage: "plus")
                }
                .disabled(format.targetPositions.count >= 8)
            } header: {
                Text("Target positions")
            } footer: {
                Text("Each question will include an item input and a position selector for every item. Add at least two named positions.")
            }
        }
    }

    @ViewBuilder
    private var inputPreview: some View {
        switch format.responseMode {
        case .typed:
            inputFieldPreview("Correct answer")

        case .choices:
            VStack(spacing: 8) {
                inputFieldPreview("Correct answer")
                inputFieldPreview("Wrong answers, separated by commas")
            }

        case .positioning:
            VStack(alignment: .leading, spacing: 8) {
                inputFieldPreview("Item to move")
                ForEach(format.targetPositions) { position in
                    Label(position.name, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func inputFieldPreview(_ title: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Input field: \(title)")
    }

    private var responseModeBinding: Binding<CustomQuestionResponseMode> {
        Binding(
            get: { format.responseMode },
            set: { format.setResponseMode($0) }
        )
    }

    private var availableLayoutItems: [CustomQuestionLayoutItem] {
        [.instructions, .media].filter { item in
            !format.layout.contains(where: { $0.kind == item })
        }
    }

    private var matchingRuleDescription: String {
        switch format.matchingRule {
        case .exact:
            return "The full answer must match an accepted answer."
        case .wordMatch:
            return "An answer is correct when it includes every word from an accepted answer. Extra words are allowed."
        case .shoquizAI:
            return "ShoquizAI evaluates whether the response has the same meaning as the accepted answer."
        }
    }

    private var isValid: Bool {
        let name = format.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, format.layout.contains(where: { $0.kind == .prompt }) else { return false }
        guard Set(format.layout.map(\.id)).count == format.layout.count,
              Set(format.layout.map(\.kind)).count == format.layout.count else { return false }
        let responseItems = Set(CustomQuestionFormat.defaultLayout(for: format.responseMode).map(\.kind))
            .subtracting([.prompt, .media, .instructions])
        guard responseItems.allSatisfy({ item in format.layout.contains(where: { $0.kind == item }) }) else {
            return false
        }
        if format.responseMode == .positioning {
            let positions = format.targetPositions.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard positions.count >= 2,
                  positions.count <= 8,
                  positions.allSatisfy({ !$0.isEmpty }),
                  Set(positions.map { $0.lowercased() }).count == positions.count,
                  Set(format.targetPositions.map(\.id)).count == format.targetPositions.count else { return false }
        }
        return true
    }

    private func addLayoutItem(_ item: CustomQuestionLayoutItem) {
        guard !format.layout.contains(where: { $0.kind == item }) else { return }
        let region: CustomQuestionLayoutRegion = item == .media ? .top : .bottom
        format.layout.append(CustomQuestionLayoutElement(kind: item, region: region))
    }

    private func deleteLayoutElements(at offsets: IndexSet) {
        format.layout.remove(atOffsets: offsets)
        if !format.layout.contains(where: { $0.kind == .prompt }) {
            format.layout.insert(CustomQuestionLayoutElement(kind: .prompt, region: .top), at: 0)
        }
        let responseItems = Set(CustomQuestionFormat.defaultLayout(for: format.responseMode).map(\.kind))
            .subtracting([.prompt, .media, .instructions])
        for item in responseItems where !format.layout.contains(where: { $0.kind == item }) {
            if let required = CustomQuestionFormat.defaultLayout(for: format.responseMode).first(where: { $0.kind == item }) {
                format.layout.append(required)
            }
        }
    }

    private func moveLayoutElements(from source: IndexSet, to destination: Int) {
        format.layout.move(fromOffsets: source, toOffset: destination)
    }
}

private struct CustomQuestionFormatLayoutCanvas: View {
    @Binding var layout: [CustomQuestionLayoutElement]
    @State private var draggedElementID: String?
    @State private var activeDropRegion: CustomQuestionLayoutRegion?

    var body: some View {
        VStack(spacing: 10) {
            region(.top)
            HStack(alignment: .top, spacing: 8) {
                region(.leading)
                    .frame(width: 78)
                region(.center)
                    .layoutPriority(1)
                region(.trailing)
                    .frame(width: 78)
            }
            region(.bottom)
        }
        .padding(12)
        .padding(.top, 18)
        .frame(maxWidth: .infinity, minHeight: 270)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.secondary.opacity(0.1))
        )
        .overlay(alignment: .topLeading) {
            Text("LIVE LAYOUT")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(8)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Question layout canvas")
        .accessibilityHint("Drag an element to another area. The Elements section also has a position menu for each element.")
    }

    @ViewBuilder
    private func region(_ region: CustomQuestionLayoutRegion) -> some View {
        let elements = layout.filter { $0.region == region }
        VStack(alignment: .leading, spacing: 6) {
            Text(region.title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            if elements.isEmpty {
                Text("Drop here")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 34, alignment: .center)
            } else {
                ForEach(elements) { element in
                    Group {
                        if region == .leading || region == .trailing {
                            VStack(spacing: 4) {
                                Image(systemName: element.kind.symbol)
                                Text(element.kind.title)
                                    .lineLimit(3)
                                    .multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, minHeight: 42)
                        } else {
                            HStack(spacing: 6) {
                                Image(systemName: element.kind.symbol)
                                Text(element.kind.title)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .font(.caption.weight(.medium))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .padding(.horizontal, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Color.primary.opacity(0.07))
                    )
                    .onDrag {
                        draggedElementID = element.id
                        return NSItemProvider(object: element.id as NSString)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(element.kind.title), \(region.title) area")
                    .accessibilityHint("Drag this element to another area. You can also use its position menu in the Elements section.")
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(activeDropRegion == region ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.035))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(
                    activeDropRegion == region ? Color.accentColor : Color.secondary.opacity(0.2),
                    lineWidth: activeDropRegion == region ? 2 : 1
                )
        }
        .onDrop(of: [UTType.text], isTargeted: dropTargetBinding(for: region)) { providers in
            guard !providers.isEmpty,
                  let elementID = draggedElementID,
                  let index = layout.firstIndex(where: { $0.id == elementID }) else {
                draggedElementID = nil
                activeDropRegion = nil
                return false
            }

            withAnimation(.spring()) {
                layout[index].region = region
            }
            draggedElementID = nil
            activeDropRegion = nil
            return true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(region.title) layout area")
        .accessibilityHint("Drop question elements here to place them in this area.")
    }

    private func dropTargetBinding(for region: CustomQuestionLayoutRegion) -> Binding<Bool> {
        Binding(
            get: { activeDropRegion == region },
            set: { isTargeted in
                if isTargeted {
                    activeDropRegion = region
                } else if activeDropRegion == region {
                    activeDropRegion = nil
                }
            }
        )
    }
}

private struct LiquidGlassButtonStyleIfAvailable: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.buttonStyle(.glass)
        } else {
            content
        }
    }
}
