//
//  OnboardingPage.swift
//  OnboardingPage
//
//  Created by kat on 9/17/26.
//


import SwiftUI

// MARK: - Page Model

struct OnboardingPage {
    let icon: String
    let title: String
    let message: String
    var items: [OnboardingItem] = []
}

enum OnboardingItem: Identifiable {
    // keys: every UserDefaults/AppStorage key this single toggle should control
    case toggle(keys: [String], title: String, subtitle: String? = nil, icon: String? = nil, defaultValue: Bool = false)
    case info(icon: String, text: String)
    case modePicker(title: String)
    case modePreview
    case textField(key: String, title: String, placeholder: String, icon: String? = nil)
    case containerTransfer

    var id: String {
        switch self {
        case .toggle(let keys, _, _, _, _): return "toggle-\(keys.joined(separator: "-"))"
        case .info(_, let text): return "info-\(text)"
        case .modePicker(let title): return "modePicker-\(title)"
        case .modePreview: return "modePreview"
        case .textField(let key, _, _, _): return "text-\(key)"
        case .containerTransfer: return "container-transfer"
        }
    }
}

// MARK: - Main View

struct QueWelcomeOnboardingView: View {
    let onFinish: () -> Void

    @State private var page = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            icon: "sparkles",
            title: "Welcome to Shoquiz",
            message: "Thanks for using Shoquiz. Let's walk through how to use the app."
        ),
        OnboardingPage(
            icon: "doc.plaintext",
            title: "How to use the app",
            message: "When start a quiz or enter Study Mode, a pop-up will appear with your quiz material. Once you finish the quiz, or tap \"Done\", the pop-up will disappear."
        ),
        OnboardingPage(
                   icon: "square.grid.2x2.fill",
                   title: "Pick your app style",
                   message: "",
                   items: [
                       .modePicker(title: "Choose how Shoquiz looks and feels"),
                       .modePreview
                   ]
               ),
        OnboardingPage(
            icon: "person.fill",
            title: "Personalization",
            message: "",
            items: [
                .textField(
                    key: "shareDisplayName",
                    title: "What's your name?",
                    placeholder: "Name",
                    icon: "person.fill"
                ),
               // .modePicker(title: "Pick your app style"),
               /// .toggle(
                  ///  keys: ["debugFakeMembership"],
                    /// title: "Are you a beta tester?",
                  ///  subtitle: "Turns on Paid Features.",
                   /// icon: "app.connected.to.app.below.fill",
                   /// defaultValue: true
            ///    ),
                .toggle(
                    keys: ["studyflashcards", "apkg"],
                    title: "Have you used Anki?",
                    subtitle: "Turns on Flashcards and APKG support.",
                    icon: "lanyardcard.fill",
                    defaultValue: false
                )
            ]
        )
    ]

    private var visiblePages: [OnboardingPage] {
#if targetEnvironment(macCatalyst)
        return pages
#else
        guard ShoquizContainerExporter.isAvailable else { return pages }
        return pages + [
            OnboardingPage(
                icon: "arrow.down.app",
                title: "Bring over your Shoquiz data",
                message: "If another Shoquiz app is still installed, you can copy its container into this SideStore build.",
                items: [.containerTransfer]
            )
        ]
#endif
    }

    var body: some View {
        VStack {
            TabView(selection: $page) {
                ForEach(Array(visiblePages.enumerated()), id: \.offset) { index, content in
                    OnboardingPageView(page: content)
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            if #available(iOS 26.0, *) {
                Button {
                    if page < visiblePages.count - 1 {
                        withAnimation {
                            page += 1
                        }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(page < visiblePages.count - 1 ? "Next" : "Get Started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding(.horizontal, 40)
                .padding(.bottom, 24)
            } else {
                Button {
                    if page < visiblePages.count - 1 {
                        withAnimation {
                            page += 1
                        }
                    } else {
                        onFinish()
                    }
                } label: {
                    Text(page < visiblePages.count - 1 ? "Next" : "Get Started")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 40)
                .padding(.bottom, 24)            }
        }
    }
}

// MARK: - Single Page View

private struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {
                    Image(systemName: page.icon)
                        .font(.system(size: page.items.isEmpty ? 64 : 44))
                        .foregroundStyle(Color.accentColor)

                    Text(page.title)
                        .font(.title.bold())
                        .multilineTextAlignment(.center)

                    if !page.message.isEmpty {
                        Text(page.message)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                    }

                    if !page.items.isEmpty {
                        VStack(spacing: 12) {
                            ForEach(page.items) { item in
                                OnboardingItemView(item: item)
                            }
                        }
                        .padding(.horizontal, 32)
                        .padding(.top, 8)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geo.size.height)   // centers when it fits, scrolls when it doesn't
                .padding(.bottom, 40)                // clears the page dots
            }
        }
    }
}

// MARK: - Item Renderer

private struct OnboardingItemView: View {
    let item: OnboardingItem

    var body: some View {
        switch item {
        case .toggle(let keys, let title, let subtitle, let icon, let defaultValue):
            MultiKeyToggleRow(keys: keys, title: title, subtitle: subtitle, icon: icon, defaultValue: defaultValue)

        case .info(let icon, let text):
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(.secondary)
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)

        case .modePicker(let title):
            ModePickerRow(title: title)
        case .modePreview:
            ModePreviewRow()
        case .textField(let key, let title, let placeholder, let icon):
            NameFieldRow(key: key, title: title, placeholder: placeholder, icon: icon)
        case .containerTransfer:
            ShoquizContainerTransferButton(onboardingStyle: true)
        }
    }
}

// MARK: - App style (Simple / Normal / Projects) picker, with a
// description of the selected mode shown underneath.

private struct ModePickerRow: View {
    let title: String

    @AppStorage("libraryMode") private var libraryModeRaw: String = LibraryMode.projects.rawValue

    private var selection: LibraryMode {
        let mode = LibraryMode(rawValue: libraryModeRaw) ?? .projects
        // .normal isn't offered in this picker, so treat it as projects
        return mode == .normal ? .projects : mode
    }

    private var selectionBinding: Binding<LibraryMode> {
        Binding(
            get: { selection },
            set: { libraryModeRaw = $0.rawValue }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.medium))

            Picker("App Style", selection: selectionBinding) {
                ForEach(LibraryMode.allCases.filter { $0 != .normal }) { mode in
                    Text(mode.displayName).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(selection.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.easeInOut(duration: 0.2), value: libraryModeRaw)
        }
        // .padding(12)                                                  <- deleted
        // .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))  <- deleted
        .onAppear {
            if libraryModeRaw == LibraryMode.normal.rawValue
                || LibraryMode(rawValue: libraryModeRaw) == nil {
                libraryModeRaw = LibraryMode.projects.rawValue
            }
        }
    }
}

// MARK: - A toggle row backed by one or more UserDefaults/AppStorage keys

private struct MultiKeyToggleRow: View {
    let keys: [String]
    let title: String
    let subtitle: String?
    let icon: String?
    let defaultValue: Bool

    @State private var isOn: Bool

    init(keys: [String], title: String, subtitle: String?, icon: String?, defaultValue: Bool) {
        self.keys = keys
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.defaultValue = defaultValue

        // Persist the default for any key that has nothing stored yet,
        // so an untouched toggle still actually takes effect.
        for key in keys where UserDefaults.standard.object(forKey: key) == nil {
            UserDefaults.standard.set(defaultValue, forKey: key)
        }

        // Seed initial state from the first key (assumes keys are kept in sync)
        let stored = UserDefaults.standard.object(forKey: keys.first ?? "") as? Bool
        _isOn = State(initialValue: stored ?? defaultValue)
    }

    var body: some View {
        if #available(iOS 17.0, *) {
            HStack {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Toggle("", isOn: $isOn)
                    .labelsHidden()
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .onChange(of: isOn) { _, newValue in
                for key in keys {
                    UserDefaults.standard.set(newValue, forKey: key)
                }
            }
        } else {
            HStack {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Toggle("", isOn: $isOn)
                    .labelsHidden()
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
            .onChange(of: isOn) { newValue in
                for key in keys {
                    UserDefaults.standard.set(newValue, forKey: key)
                }
            }        }
    }
}

private struct NameFieldRow: View {
    let key: String
    let title: String
    let placeholder: String
    let icon: String?

    @State private var text: String

    init(key: String, title: String, placeholder: String, icon: String?) {
        self.key = key
        self.title = title
        self.placeholder = placeholder
        self.icon = icon
        _text = State(initialValue: UserDefaults.standard.string(forKey: key) ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let icon {
                    Image(systemName: icon)
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)
                }
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
            TextField(placeholder, text: $text)
                .textFieldStyle(.roundedBorder)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
        .onChange(of: text) { newValue in
            UserDefaults.standard.set(newValue, forKey: key)
        }
    }
}
private struct ModePreviewRow: View {
    @AppStorage("libraryMode") private var libraryModeRaw: String = LibraryMode.projects.rawValue

    private var mode: LibraryMode {
        let m = LibraryMode(rawValue: libraryModeRaw) ?? .projects
        return m
    }

    var body: some View {
        AppStylePreview(mode: mode)
    }
}
