//
//  SettingsView.swift
//  SettingsView
//
//  Created by kat on 8/17/26.
//

import SwiftUI
import PhotosUI
import StoreKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    @Binding var showGearVariant: Bool
    @Binding var worksheetscanlibrary: Bool
    @Binding var refreshintoolbar: Bool
    @Binding var makerredesign: Bool
#if !targetEnvironment(macCatalyst)
    var classicKeyboard: OldOSKeyboardController? = nil
#endif
    @AppStorage("shareDisplayName")
    private var shareDisplayName: String = ""
    @AppStorage("useListLayout")
    private var useListLayout: Bool = false
    @AppStorage("webQuizzesEnabled")
    private var webQuizzesEnabled: Bool = true
    @AppStorage("customAccentColor")
    private var customAccentColor: String = "system"
    @AppStorage("debugFakeMembership")
    private var debugFakeMembership: Bool = false
    @AppStorage("debugMeEverything")
    private var debugMeEverything: Bool = false
    @AppStorage("debugFakeMaker")
    private var debugFakeMaker: Bool = false
    @AppStorage("explanationunsup")
    private var explanationunsup: Bool = false
    @AppStorage("studyflashcards")
    private var studyflashcards: Bool = false
    @AppStorage("ankimode")
    private var ankimode: Bool = false
    @AppStorage("trophieson")
    private var trophieson: Bool = false
    @AppStorage("trophycircle")
    private var trophycircle: Bool = false
    @AppStorage("antidrama")
    private var antidrama: Bool = false
    @AppStorage("libraryMode")
    private var libraryModeRaw: String = LibraryMode.projects.rawValue
    @AppStorage("analyticsOptOut") private var analyticsOptOut = false
    @AppStorage(ShoquizAIModel.storageKey)
    private var aiModelRaw = ShoquizAIModel.defaultModel.rawValue
    @AppStorage("AB_quizLibraryBackground") private var quizLibraryBackground: Bool = false
    @State private var showPlus = false
    @State private var showLinkAI = false
    @State private var showAdvancedProviderPrompt = false
    @State private var showAdvancedProviders = false
    @State private var showPurchasesDisabled = false
    #if targetEnvironment(macCatalyst)
    @AppStorage("macSaveFolderName") private var macSaveFolderName = ""
    @State private var showSaveFolderPicker = false
    #endif

    

    // MARK: Library Background + App Icon (Plus)
    @AppStorage("libraryBackground")
    private var libraryBackgroundRaw: String = LibraryBackgroundPreset.none.rawValue
    @AppStorage(AppIconChoice.selectedIDStorageKey)
    private var currentIconID = AppIconChoice.id(forAlternateName: UIApplication.shared.alternateIconName)

    private var libraryModeSelection: Binding<LibraryMode> {
        Binding(
            get: { LibraryMode(rawValue: libraryModeRaw) ?? .normal },
            set: { libraryModeRaw = $0.rawValue }
        )
    }
    private var currentLibraryModeDescription: String {
        (LibraryMode(rawValue: libraryModeRaw) ?? .normal).subtitle
    }

    private var selectedAIModel: ShoquizAIModel {
        if let stored = ShoquizAIModel(rawValue: aiModelRaw), stored.isSelectable {
            return stored
        }
        return ShoquizAIModel.defaultModel
    }

    private var aiModelSelection: Binding<ShoquizAIModel> {
        Binding(
            get: { selectedAIModel },
            set: { aiModelRaw = $0.rawValue }
        )
    }

    private var isEffectivelyPlus: Bool {
#if targetEnvironment(macCatalyst)
return true
#else
if #available(iOS 16.0, *) {
    return store.isPlus || debugFakeMembership || TrialManager.shared.isTrialActive
} else {
    return true
}
#endif
}

#if !targetEnvironment(macCatalyst)
    // The iOS 4 icon turns on the Classic Interface. During the free promo
    // (until Dec 22, 2026) that works for everyone, not just Plus.
    private var usesClassicUI: Bool {
        currentIconID == AppIconChoice.classicInterfaceID
            && (isEffectivelyPlus || FreePromo.isActive)
    }
#else
    private var usesClassicUI: Bool { false }
#endif

    private var usesUniversalLibraryBackground: Bool {
        quizLibraryBackground || usesClassicUI
    }

    @AppStorage("AB")
    private var AB: Bool = true
    @ObservedObject private var store = StoreManager.shared

    private var hasCustomAccentMembership: Bool {
        debugFakeMembership || store.isPlus
    }
    private var hasManualMaker: Bool {
        debugFakeMaker || store.isPlus
    }
    private var selectedColor: Binding<Color> {
        Binding(
            get: {
                Color.fromHex(customAccentColor)
            },
            set: { newColor in
                customAccentColor = newColor.toHex() ?? "system"
            }
        )
    }

    var body: some View {
        settingsRoot
        .alert("Icon Error", isPresented: Binding(
            get: { iconError != nil },
            set: { if !$0 { iconError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(iconError ?? "")
        }
        .alert("Purchases Not Allowed", isPresented: $showPurchasesDisabled) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("In-app purchases are turned off on this device. Ask your parent or guardian, or your device administrator (MDM), to allow purchases, then try again.")
        }
        .task {
            await store.refreshEntitlements()
        }
    }

    @ViewBuilder
    private var settingsRoot: some View {
#if !targetEnvironment(macCatalyst)
        settingsNavigation
            .modifier(ClassicUIThemeModifier(isEnabled: usesClassicUI))
            .modifier(OptionalClassicKeyboardHostModifier(
                keyboard: classicKeyboard,
                isEnabled: usesClassicUI
            ))
#else
        settingsNavigation
#endif
    }

    private var settingsNavigation: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    settingsContent
                        .navigationTitle("Settings")
                        .toolbar {
                            ToolbarItem(placement: .navigationBarLeading) {
                                closeButton
                            }
                        }
                }
            } else {
                NavigationView {
                    settingsContent
                        .navigationTitle("Settings")
                        .navigationBarItems(
                            leading: closeButton
                        )
                }
                .navigationViewStyle(.stack)
            }
        }
    }

    // MARK: - Icon selection

    @State private var iconError: String?
    @State private var isChangingIcon = false

    private func selectIcon(_ choice: AppIconChoice) {
        guard !isChangingIcon, currentIconID != choice.id else { return }
        guard UIApplication.shared.supportsAlternateIcons else {
            iconError = "supportsAlternateIcons is false"
            return
        }

        isChangingIcon = true

        Task { @MainActor in
            defer { isChangingIcon = false }
            var lastError = "The app wasn't active. Try again."

            for attempt in 0..<3 {
                try? await Task.sleep(nanoseconds: UInt64(350_000_000 * (attempt + 1)))

                guard UIApplication.shared.applicationState == .active else { continue }

                do {
                    try await UIApplication.shared.setAlternateIconName(choice.alternateName)
                    currentIconID = choice.id
                    return
                } catch {
                    lastError = error.localizedDescription
                }
            }
            iconError = lastError
        }
    }

    // MARK: - Customization sections (Plus, plus free promo items)

    @ViewBuilder
    private var customizationSections: some View {
        if #available(iOS 16.0, *) {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(LibraryBackgroundPreset.allCases.filter {
                        $0 != .custom
                        && ($0 != .stripes || usesClassicUI)
                        && (isEffectivelyPlus || FreePromo.freeBackgrounds.contains($0))
                    }) { preset in
                        Button {
                            libraryBackgroundRaw = preset.rawValue
                        } label: {
                            VStack(spacing: 6) {
                                Group {
                                    if preset == .stripes {
                                        Image("IOS4Stripes")
                                            .resizable()
                                            .frame(width: 64, height: 64)
                                            .clipped()
                                    } else {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(
                                                preset == .none
                                                ? AnyShapeStyle(Color.secondary.opacity(0.2))
                                                : AnyShapeStyle(
                                                    LinearGradient(
                                                        colors: preset.colors,
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                            )
                                    }
                                }
                                .frame(width: 64, height: 64)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay {
                                    if preset == .none {
                                        Image(systemName: "nosign")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .overlay {
                                    if libraryBackgroundRaw == preset.rawValue {
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(Color.accentColor, lineWidth: 3)
                                    }
                                }
                                
                                Text(preset.title)
                                    .font(.caption)
                                    .foregroundStyle(.primary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            
            // Custom photo is Shoquiz+ only
            if isEffectivelyPlus {
                LibraryBackgroundPhotoButton()
            }
            
        } header: {
            Text(usesUniversalLibraryBackground ? "Universal Background" : "Library Background")
        } footer: {
            Text(usesUniversalLibraryBackground ? "Shown behind several places." : "Shown behind your Library.")
        }
    }
#if !targetEnvironment(macCatalyst)
        Section {
            ForEach(AppIconChoice.all.filter {
                isEffectivelyPlus || FreePromo.freeIconIDs.contains($0.id)
            }) { choice in
                Button {
                    selectIcon(choice)
                } label: {
                    HStack(spacing: 14) {
                        Image(choice.previewImage)
                            .resizable()
                            .frame(width: 48, height: 48)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                        Text(choice.title)
                            .foregroundStyle(.primary)

                        Spacer()

                        if currentIconID == choice.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
        } header: {
            Text("App Icon")
        } footer: {
            if isEffectivelyPlus {
                Text("Selecting the iOS 4 icon automatically uses the Classic Interface.")
            } else {
                Text("Selecting the iOS 4 icon automatically uses the Classic Interface. The iOS 4 and iOS 26 icons and the Stripes and None backgrounds are free until December 22, 2026. Shoquiz+ unlocks everything.")
            }
        }


#endif
    }

    // MARK: - Settings Content
    @ViewBuilder
    private var settingsContent: some View {
        if usesClassicUI {
            if #available(iOS 16.0, *) {
                settingsForm
                    .listStyle(.grouped)
                    .scrollContentBackground(.hidden)
            } else {
                settingsForm
                    .listStyle(.grouped)
            }
        } else {
            settingsForm
        }
    }

    private var settingsForm: some View {
        Form {
            // MARK: App Style
            if #available(iOS 16.0, *) {
                Section {
                    if #available(iOS 16.0, *) {
                        if debugMeEverything {
                            Picker("App Style", selection: libraryModeSelection) {
                                ForEach(LibraryMode.allCases) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                        } else {
                            Picker("App Style", selection: libraryModeSelection) {
                                ForEach(LibraryMode.allCases.filter { $0 != .normal }) { mode in
                                    Text(mode.displayName).tag(mode)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                    } else {
                        Picker("App Style", selection: libraryModeSelection) {
                            ForEach(LibraryMode.allCases.filter { $0 != .simple && $0 != .teacher }) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    
                    Text(currentLibraryModeDescription)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("App Style")
                } footer: {
                    if #available(iOS 16.0, *) {
                        Text("Simple is great for young learners and uses a bigger, easier interface. Projects lets you group quizzes with files, images, and links. Teacher has tools for Teachers, like Converters, and HTML Builder.")
                    } else {
                        Text("Projects lets you group quizzes with files, images, and links.")
                    }
                }
            }
            
            // MARK: General
            Section {
                Toggle(
                    "Compact Mode",
                    isOn: $useListLayout
                )
                Toggle(
                    "Web Quizzes",
                    isOn: $webQuizzesEnabled
                )
            } footer: {
                Text("Use a compact List instead of Library Cards. Turn on Web Quizzes to browse and add quizzes from the web.")
            }
#if targetEnvironment(macCatalyst)
Section {
    HStack {
        Text("Save quizzes in")
        Spacer()
        Text(macSaveFolderName.isEmpty ? "Shoquiz (default)" : macSaveFolderName)
            .foregroundStyle(.secondary)
    }
    Button("Choose Folder…") { showSaveFolderPicker = true }
        .fileImporter(
            isPresented: $showSaveFolderPicker,
            allowedContentTypes: [.folder]
        ) { result in
            if case .success(let folder) = result { MacSaveFolder.set(folder) }
        }
    if !macSaveFolderName.isEmpty {
        Button("Reset to Default", role: .destructive) { MacSaveFolder.reset() }
    }
} header: {
    Text("Saving")
} footer: {
    Text("Choose any folder. Quizzes you create are saved there.")
}
#endif
#if !targetEnvironment(macCatalyst)
            if !ShoquizBuildMode.isSideStore {
                if #available(iOS 16.0, *) {
                    Button("Shoquiz+") {
                        if AppStore.canMakePayments {
                            showPlus = true
                        } else {
                            showPurchasesDisabled = true
                        }
                    }
                    .sheet(isPresented: $showPlus) { ShoquizPlusView() }
                }
            }

            if ShoquizContainerExporter.isAvailable {
                Section {
                    ShoquizContainerTransferButton()
                } header: {
                    Text("SideStore")
                } footer: {
                    Text("Transfer data from an existing Shoquiz app container on this iPhone. Shoquiz restarts after a successful transfer.")
                }
            }
#endif
            Section {
                Picker("AI Model", selection: aiModelSelection) {
                    ForEach(ShoquizAIModel.allCases.filter(\.isSelectable)) { model in
                        Text(model.title).tag(model)
                    }
                }
                .pickerStyle(.menu)

                if #available(iOS 16.0, macOS 13.0, *) {
                    Button("Advanced Providers…") {
                        showAdvancedProviderPrompt = true
                    }
                    .alert("Advanced AI Setup", isPresented: $showAdvancedProviderPrompt) {
                        Button("Continue") { showAdvancedProviders = true }
                        Button("Cancel", role: .cancel) { }
                    } message: {
                        Text("For advanced users. Enter a provider API key and model ID. Requests go directly to the selected provider and may incur charges. Keys are stored in Keychain.")
                    }
                    .sheet(isPresented: $showAdvancedProviders) {
                        AdvancedAIProvidersView()
                    }
                }
            } header: {
                Text("AI Model")
            } footer: {
                Text("AI prompts and selected study content are sent directly to your selected cloud provider. Provider use may be billed by them. API keys are stored in Keychain. Apple Foundation Models use Apple's on-device or Private Cloud Compute service.")
            }
            Button("Link your AI") { showLinkAI = true }
                .sheet(isPresented: $showLinkAI) { NavContainer { LinkAIView() } }
            Section {
                Toggle(
                    "Study Mode Flashcards",
                    isOn: $studyflashcards
                )
            } footer: {
                Text("Use flashcard-like cards in study mode.")
            }
          //  if libraryModeSelection.wrappedValue != .simple {
            //    Section {
             //       Toggle(
            //         "Trophies",
              //          isOn: $trophieson
                //    )
               // } footer: {
                 //   Text("Turns on hidden Trophies Tab")
               // }
           // }
            Section {
                Toggle(
                    "Opt out of Anonymous Analytics",
                    isOn: $analyticsOptOut
                )
            }

            // MARK: Your Name
            Section {
                TextField("Your Name", text: $shareDisplayName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
            } header: {
                Text("Quiz Sharing")
            } footer: {
                Text("Nearby devices see this name. Teachers can send quizzes to you, and you'll always be asked before anything is saved.")
            }
            
            // MARK: Help
            Section {
                NavigationLink {
                    HelpView()
                } label: {
                    Label("Help & FAQ", systemImage: "questionmark.circle")
                }
            }
            
            // MARK: Appearance
            if hasCustomAccentMembership {
                Section {
                    ColorPicker(
                        selection: selectedColor,
                        supportsOpacity: false
                    ) {
                        Text("Accent Color")
                    }
                    if customAccentColor != "system" {
                        Button("Reset Accent Color") {
                            customAccentColor = "system"
                        }
                    }
                } header: {
                    Text("Appearance")
                } footer: {
                    Text("Choose a custom accent color for Shoquiz.")
                }
            }

            // MARK: Library Background + App Icon
            // Plus users get everything; everyone else gets the free promo
            // items (iOS 4 / iOS 26 icons, Stripes / None backgrounds) until Dec 22, 2026.
            if isEffectivelyPlus || FreePromo.isActive {
                customizationSections
            }

            // MARK: Notes
            Section {
                footer: do {
                    Text("To see recently deleted, hold with 3 fingers.")
                 //   Text("Type “qzjvpk” in a searchbar to enable DME.")
                   // Text("Type “qzjve” in a searchbar to enable Fake Membership.")
             //       Text("Type “qzjvno” in a searchbar to disable Fake Membership.")
                }
                if isEffectivelyPlus, #unavailable(iOS 16.0) {
                    Section {
                        Text("Since some newer features aren't available on iOS 15, we're unlocking all available Shoquiz+ perks for you at no cost. Enjoy! You can revisit this anytime in Settings.")
                    }
                }
            }

            

            Section {
                            SettingsLinkButtons()
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowBackground(Color.clear)
                        }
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

#if !targetEnvironment(macCatalyst)
private struct OptionalClassicKeyboardHostModifier: ViewModifier {
    var keyboard: OldOSKeyboardController?
    var isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if let keyboard {
            content.oldOSKeyboardHost(keyboard, isEnabled: isEnabled)
        } else {
            content
        }
    }
}
#endif

// MARK: - Color Helpers

extension Color {

    static func fromHex(_ hex: String) -> Color {
        guard hex != "system" else {
            return .accentColor
        }
        var sanitized = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized = sanitized.replacingOccurrences(
            of: "#",
            with: ""
        )
        guard
            sanitized.count == 6,
            let value = UInt64(
                sanitized,
                radix: 16
            )
        else {
            return .accentColor
        }
        let red = Double(
            (value >> 16) & 0xFF
        ) / 255.0
        let green = Double(
            (value >> 8) & 0xFF
        ) / 255.0
        let blue = Double(
            value & 0xFF
        ) / 255.0
        return Color(
            red: red,
            green: green,
            blue: blue
        )
    }

    func toHex() -> String? {
        #if os(iOS)
        let uiColor = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard uiColor.getRed(
            &red,
            green: &green,
            blue: &blue,
            alpha: &alpha
        ) else {
            return nil
        }
        return String(
            format: "#%02X%02X%02X",
            Int(red * 255),
            Int(green * 255),
            Int(blue * 255)
        )
        #else
        return nil
        #endif
    }
}

private struct AdvancedAIProvidersView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ShoquizAIModel.storageKey) private var aiModelRaw = ShoquizAIModel.defaultModel.rawValue
    @State private var provider: ShoquizAIProvider = .openAI
    @State private var modelID = ""
    @State private var apiKey = ""
    @State private var hasSavedAPIKey = false
    @State private var alertMessage: String?

    var body: some View {
        NavigationView {
            Form {
                Section("Provider") {
                    Picker("Provider", selection: $provider) {
                        ForEach(ShoquizAIProvider.allCases) { provider in
                            Text(provider.title).tag(provider)
                        }
                    }
                    .onChange(of: provider) { _ in loadProvider() }
                }

                Section("API Configuration") {
                    TextField("Model ID", text: $modelID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("API key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text(hasSavedAPIKey
                         ? "An API key is saved securely. Leave this field blank to keep it."
                         : "Enter the API key from your provider account.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Button("Save Provider", action: saveProvider)

                    if hasSavedAPIKey {
                        Button("Remove Provider", role: .destructive, action: removeProvider)
                    }
                }

                Section {
                    Text("Enter the exact model ID supported by your API account. Requests go directly from Shoquiz to the selected provider using your API key. Provider data terms and charges apply.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Advanced Providers")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarItems(trailing: Button("Done") { dismiss() })
        }
        .navigationViewStyle(.stack)
        .onAppear(perform: loadProvider)
        .alert("Advanced Providers", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { alertMessage = nil }
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func loadProvider() {
        modelID = ShoquizAdvancedProviderConfiguration.modelID(for: provider) ?? ""
        hasSavedAPIKey = ShoquizAdvancedProviderConfiguration.isConfigured(for: provider)
        apiKey = ""
    }

    private func saveProvider() {
        do {
            try ShoquizAdvancedProviderConfiguration.save(
                provider: provider,
                modelID: modelID,
                apiKey: apiKey
            )
            aiModelRaw = model(for: provider).rawValue
            apiKey = ""
            hasSavedAPIKey = true
            alertMessage = "Provider saved and selected."
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func removeProvider() {
        do {
            try ShoquizAdvancedProviderConfiguration.remove(provider: provider)
            if aiModelRaw == model(for: provider).rawValue {
                aiModelRaw = ShoquizAIModel.defaultModel.rawValue
            }
            modelID = ""
            apiKey = ""
            hasSavedAPIKey = false
            alertMessage = "Provider configuration removed."
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func model(for provider: ShoquizAIProvider) -> ShoquizAIModel {
        switch provider {
        case .openAI: return .openAI
        case .gemini: return .gemini
        case .anthropic: return .anthropic
        }
    }
}


// MARK: - Preview

struct SettingsView_Previews: PreviewProvider {

    static var previews: some View {
        SettingsPreviewWrapper()
    }
}

private struct SettingsPreviewWrapper: View {

    @State private var showGearVariant = false
    @State private var worksheetscanlibrary = false
    @State private var refreshintoolbar = false
    @State private var makerredesign = false

    var body: some View {
        SettingsView(
            showGearVariant: $showGearVariant,
            worksheetscanlibrary: $worksheetscanlibrary,
            refreshintoolbar: $refreshintoolbar,
            makerredesign: $makerredesign
        )
    }
}
