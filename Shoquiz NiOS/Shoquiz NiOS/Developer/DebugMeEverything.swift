//
//  DebugMeEverything.swift
//  DebugMeEverything
//
//  Created by kat on 6//26.
//

import SwiftUI
import StoreKit

struct DebugMeEverythingView: View {

    // MARK: - State

    @ObservedObject private var store = StoreManager.shared
    @State private var status = "Tap a button"
    @State private var vm = ShoquizViewModel()
    @State private var dummyCopyCount = 70
    @State private var showRemovedAlert = false

    @AppStorage("debugFakeMembership") private var debugFakeMembership = false
    @AppStorage("debugMeEverything") private var debugMeEverything = false
    @AppStorage("hahasometimes") private var hahasometimes = false
    @AppStorage("trophycircle") private var trophycircle = false
    @AppStorage("piracy") private var piracy = false
    @AppStorage("apkg") private var apkg = false
    @AppStorage("storey") private var storey = false
    @AppStorage("glassyscan") private var glassyscan = false
    @AppStorage("glassyapkg") private var glassyapkg = false
    @AppStorage("trophieson") private var trophieson = false
    @AppStorage("simpleMode") private var simpleMode = false
    @AppStorage("explanationunsup") private var explanationunsup = false
    @AppStorage("AB") private var AB = true
    @AppStorage("AB_showGearVariant") private var showGearVariant = false
    @AppStorage("AB_worksheetscanlibrary") private var worksheetscanlibrary = false
    @AppStorage("AB_refreshintoolbar") private var refreshintoolbar = false
    @AppStorage("AB_makerredesign") private var makerredesign = false
    @AppStorage("AB_relayout") private var relayout = true
    @AppStorage("AB_engagement") private var engagement = false
    @AppStorage("AB_foldernavi") private var foldernavi = false
    @AppStorage("AB_nonscroll") private var nonscroll = false
    @AppStorage("AB_symbolsplus") private var symbolsplus = false
    @AppStorage("AB_cardexpand") private var cardexpand = false
    @AppStorage("AB_cardexpandre") private var cardexpandre = false
    @AppStorage("AB_circlelist") private var circlelist = false
    @AppStorage("AB_toolbarassist") private var toolbarassist = false
    @AppStorage("AB_toolteacher") private var toolteacher = false
    @AppStorage("AB_scannerredesign") private var useRedesign = false
    @AppStorage("ab_liquidGlassFolderCards") private var liquidGlassFolderCards = false
    @AppStorage("AB_quizLibraryBackground") private var quizLibraryBackground = false

    // MARK: - Retired experiments

    /// UserDefaults keys for experiments that bootstrap() forces on.
    private static let retiredKeys = [
        "AB_relayout",
        "AB_makerredesign",
        "AB_refreshintoolbar",
        "AB_cardexpand",
        "explanationunsup"
    ]

    // MARK: - Actions

    private func refreshEntitlements() {
        Task {
            await store.refreshEntitlements()
            status = "Refreshed entitlements"
        }
    }

    private func restorePurchases() {
        Task {
            await store.restore()
            status = "Restore complete"
        }
    }

    private func showRandomLine() {
        let lines = [
            "Here's to the crazy ones. The misfits. The rebels. The troublemakers. The round pegs in the square holes. The ones who see things differently. They're not fond of rules. And they have no respect for the status quo. You can quote them, disagree with them, glorify or vilify them. About the only thing you can't do is ignore them. Because they change things. They push the human race forward. And while some may see them as the crazy ones, we see genius. Because the people who are crazy enough to think they can change the world, are the ones who do.",
            "world of war cart on discord for 18 hours straight",
            ">_< i am an alive button stop touching me",
            "wow! you found the secret code email me with the subject “i am fucking stupid” to claim ur prize! ⸝⸝> ᴗ•⸝⸝"
        ]
        status = lines.randomElement() ?? lines[0]
    }

    func copyDummyQuizzes() {
        guard let sourceURL = Bundle.main.url(forResource: "copy", withExtension: "") else {
            status = "quiz not found in app bundle"
            return
        }

        let documentsURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        )[0]

        do {
            for number in 1...dummyCopyCount {
                let destinationURL = documentsURL.appendingPathComponent("\(number).shoquizn")

                if FileManager.default.fileExists(atPath: destinationURL.path) {
                    try FileManager.default.removeItem(at: destinationURL)
                }

                try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            }
            status = "Created \(dummyCopyCount) dummy quizzes"
        } catch {
            status = "Copy failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Body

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

    private var debugContent: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("DEBUG ME EVERTHING")
                    .font(.largeTitle.bold())
                    .padding(.top)

               // Text("i love abliah app development")
                    // Text("abliah means and by love i absoulutely hate")
                Text("heres to the crazy ones. the ones that look at ur debug menu. the ones that hate bill wurtz.")
                    .foregroundStyle(.secondary)

                entitlementsSection
                purchaseActionsSection
                membershipSection
                featureFlagsSection
                retiredExperimentsSection
                abOverridesSection
                dummyQuizSection
                statusSection

                Text("TEST CARDS")
                    .font(.headline)
                    .padding(.top)

                scannerOrClassicMaker
                purchaseNeededCard
                storeCard
                quizCreationDebugCard
                trophyDebugCard
            }
            .padding()
        }
        .navigationTitle("DEBUG ME EVERTHING")
        .task {
            await store.refreshEntitlements()
        }
    }

    // MARK: - Sections

    private var entitlementsSection: some View {
        GroupBox("Entitlements") {
            VStack(alignment: .leading, spacing: 4) {
                Label(
                    store.isPlus ? "Shoquiz+: Active" : "Shoquiz+: Inactive",
                    systemImage: store.isPlus ? "checkmark.circle.fill" : "xmark.circle.fill"
                )
                .frame(maxWidth: .infinity, alignment: .leading)
                caption("Shows whether StoreKit says you own Shoquiz+.")
            }
        }
    }

    private var purchaseActionsSection: some View {
        GroupBox("Purchase Actions") {
            VStack(spacing: 16) {
                if #available(iOS 26.0, *) {
                    buttonWithCaption(
                        "Refresh Entitlements",
                        hint: "Asks StoreKit again what you own. Result shows in Status.",
                        style: .glassProminent,
                        action: refreshEntitlements
                    )
                    buttonWithCaption(
                        "Restore Purchases",
                        hint: "Restores past purchases from your Apple ID. Result shows in Status.",
                        style: .glass,
                        action: restorePurchases
                    )
                    buttonWithCaption(
                        "heres to the crazy button",
                        hint: "Puts a random line of text into Status below.",
                        style: .glass,
                        action: showRandomLine
                    )
                } else {
                    buttonWithCaption(
                        "Refresh Entitlements",
                        hint: "Asks StoreKit again what you own. Result shows in Status.",
                        style: .borderedProminent,
                        action: refreshEntitlements
                    )
                    buttonWithCaption(
                        "Restore Purchases",
                        hint: "Restores past purchases from your Apple ID. Result shows in Status.",
                        style: .bordered,
                        action: restorePurchases
                    )
                    buttonWithCaption(
                        "heres to the crazy button",
                        hint: "Puts a random line of text into Status below.",
                        style: .borderless,
                        action: showRandomLine
                    )
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var membershipSection: some View {
        GroupBox("Debug Membership") {
            toggleWithCaption(
                "Fake Shoquiz+ Membership",
                hint: "Pretends you own Shoquiz+ without a purchase. Only affects this app's checks.",
                isOn: $debugFakeMembership
            )

            Text(debugFakeMembership
                 ? "Fake membership is ACTIVE."
                 : "Using real StoreKit entitlements.")
                .font(.caption)
                .foregroundStyle(debugFakeMembership ? .green : .secondary)
        }
    }

    private var featureFlagsSection: some View {
        GroupBox("Feature Flags") {
            if #available(iOS 16.0, *) {
                toggleWithCaption(
                    "dme tab",
                    hint: "Shows or hides the debug tab in the app.",
                    isOn: $debugMeEverything
                )
            }

            toggleWithCaption(
                "useless switch haha sometimes",
                hint: "Changes the text under this toggle. Does nothing else.",
                isOn: $hahasometimes
            )

            if hahasometimes {
                caption("Oh actually it does change this text")
            }

            toggleWithCaption("storey", hint: "Test flag: storey.", isOn: $storey)
            toggleWithCaption("apkg", hint: "Test flag: apkg.", isOn: $apkg)

            if #available(iOS 26.0, *) {
                toggleWithCaption(
                    "tro tro tro ur boat",
                    hint: "Turns on the trophy circle feature (iOS 26 only).",
                    isOn: $trophycircle
                )
            }

            toggleWithCaption(
                "quiz piracy fbi help me",
                hint: "Turns on the quiz piracy flag.",
                isOn: $piracy
            )

            toggleWithCaption(
                "simple    finder",
                hint: "Turns on simple finder mode.",
                isOn: $simpleMode
            )

            toggleWithCaption(
                "A/B",
                hint: "Master switch. Shows the A/B manual override section below.",
                isOn: $AB
            )

            toggleWithCaption("glassyscan", hint: "Turns on the glassy scan look.", isOn: $glassyscan)
            toggleWithCaption("glassyapkg", hint: "Turns on the glassy APKG look.", isOn: $glassyapkg)
            toggleWithCaption(
                "Universal BG",
                hint: "Uses one background across the quiz library.",
                isOn: $quizLibraryBackground
            )
        }
    }

    private var retiredExperimentsSection: some View {
        GroupBox("Retired experiments") {
            VStack(alignment: .leading, spacing: 12) {
                caption("Always on in bootstrap(), ignoring rollout % and remote force. The override below only works in DEBUG builds and fully applies on next launch.")

                toggleWithCaption(
                    "Override all retired experiments",
                    hint: "Turns every experiment listed here on or off together. Off lets you test the pre-launch behavior.",
                    isOn: Binding(
                        get: {
                            let d = UserDefaults.standard
                            return d.object(forKey: ABManager.relayoutOverrideKey) == nil
                                ? true
                                : d.bool(forKey: ABManager.relayoutOverrideKey)
                        },
                        set: { newValue in
                            let d = UserDefaults.standard
                            d.set(newValue, forKey: ABManager.relayoutOverrideKey)
                            for key in Self.retiredKeys {
                                d.set(newValue, forKey: key)
                            }
                        }
                    )
                )

                buttonWithCaption(
                    "Reset override",
                    hint: "Clears the override and turns every retired experiment back on.",
                    style: .bordered
                ) {
                    let d = UserDefaults.standard
                    d.removeObject(forKey: ABManager.relayoutOverrideKey)
                    for key in Self.retiredKeys {
                        d.set(true, forKey: key)
                    }
                    status = "Retired experiments reset"
                }

                retiredRow("Relayout", relayout)
                retiredRow("Maker Redesign", makerredesign)
                retiredRow("Refresh in Toolbar", refreshintoolbar)
                retiredRow("Card Expand", cardexpand)
                retiredRow("Explanations (unsupported)", explanationunsup)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var abOverridesSection: some View {
        if AB {
            GroupBox("A/B manual override") {
                if #available(iOS 26.0, *) {
                    toggleWithCaption("Gear Variant", hint: "Shows the gear variant (iOS 26 only).", isOn: $showGearVariant)
                    toggleWithCaption("Worksheet Scan Library", hint: "Uses the worksheet scan library (iOS 26 only).", isOn: $worksheetscanlibrary)
                }
                toggleWithCaption("Engagement", hint: "Turns on the engagement variant.", isOn: $engagement)
                toggleWithCaption("Folder Navigation (?)", hint: "Turns on folder navigation. Not sure this is finished.", isOn: $foldernavi)
                if #available(iOS 26.0, *) {
                    toggleWithCaption("Tab Bar Scrolling Off", hint: "Stops the tab bar from hiding on scroll (iOS 26 only).", isOn: $nonscroll)
                }
                toggleWithCaption("Symbols+", hint: "Shows extra symbols.", isOn: $symbolsplus)
                toggleWithCaption("Card Expand Chevron", hint: "Adds a chevron to expandable cards.", isOn: $cardexpandre)
                toggleWithCaption("Compact Fill", hint: "Packs list items tighter.", isOn: $circlelist)
                if #available(iOS 26.0, *) {
                    toggleWithCaption("Toolbar maker assistiant", hint: "Adds the assistant to the maker toolbar (iOS 26 only).", isOn: $toolbarassist)
                    toggleWithCaption("Maker Assistiant Teacher Availability", hint: "Shows teacher availability in the maker assistant (iOS 26 only).", isOn: $toolteacher)
                }
                toggleWithCaption("New scanner design", hint: "Uses the redesigned scanner.", isOn: $useRedesign)
                if #available(iOS 26.0, *) {
                    toggleWithCaption("Liquid Glass folder cards", hint: "Uses Liquid Glass on folder cards (iOS 26 only).", isOn: $liquidGlassFolderCards)
                }
                toggleWithCaption("Trophies", hint: "Turns trophies on.", isOn: $trophieson)
            }
        }
    }

    private var dummyQuizSection: some View {
        GroupBox("Dummy Quiz Copies") {
            VStack(alignment: .leading, spacing: 12) {
                Stepper(
                    "Copies: \(dummyCopyCount)",
                    value: $dummyCopyCount,
                    in: 1...100
                )
                caption("How many copies of the bundled quiz to make in Documents.")

                if #available(iOS 26.0, *) {
                    buttonWithCaption(
                        "Copy Dummy",
                        hint: "Makes the number of copies above, named 1.shoquizn, 2.shoquizn, and so on.",
                        style: .glassProminent
                    ) { copyDummyQuizzes() }
                } else {
                    buttonWithCaption(
                        "Copy Benjamin Franklin",
                        hint: "Makes the number of copies above, named 1.shoquizn, 2.shoquizn, and so on.",
                        style: .borderedProminent
                    ) { copyDummyQuizzes() }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var statusSection: some View {
        GroupBox("Status") {
            Text(status)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Test Cards

    @ViewBuilder
    private var scannerOrClassicMaker: some View {
#if !targetEnvironment(macCatalyst)
        if #available(iOS 26.0, *) {
            WorksheetScannerView()
        } else {
           // QuizMakerViewClassic()
            QuizMakerView()
        }
#else
    //    QuizMakerViewClassic()
        QuizMakerView()
#endif
    }

    private var purchaseNeededCard: some View {
        Group {
            if #available(iOS 26.0, *) {
                Button { showRemovedAlert = true } label: { purchaseNeededLabel }
                    .buttonStyle(.glassProminent)
            } else {
                Button { showRemovedAlert = true } label: { purchaseNeededLabel }
                    .buttonStyle(.borderless)
            }
        }
        .alert("uh didnt uu remove thar or somethin", isPresented: $showRemovedAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private var purchaseNeededLabel: some View {
        VStack(spacing: 16) {
            Image(systemName: "cart.fill")
                .font(.system(size: 50))
                .foregroundStyle(.white)
            Text("purchase needed view")
                .font(.title.bold())
                .foregroundStyle(.white)
            Text("test in app purchese")
                .font(.subheadline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 220)
        .background(.dmered)
    }

    private var storeCard: some View {
        Group {
            if #available(iOS 26.0, *) {
                NavigationLink { ShoquizPlusView() } label: { storeLabel }
                    .buttonStyle(.glassProminent)
            } else {
                NavigationLink { ShoquizPlusView() } label: { storeLabel }
                    .buttonStyle(.borderless)
            }
        }
    }

    private var storeLabel: some View {
        VStack(spacing: 16) {
            Image(systemName: "fork.knife")
                .font(.system(size: 50))
                .foregroundStyle(.white)
            Text("eatieng the supermarkeey")
                .font(.title.bold())
                .foregroundStyle(.white)
            Text("whole foods is free now")
                .font(.subheadline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 220)
        .background(.dmeblue)
    }

    private var quizCreationDebugCard: some View {
        Group {
            if #available(iOS 26.0, *) {
                NavigationLink { QuizCreationChooserViewDeb() } label: { quizCreationDebugLabel }
                    .buttonStyle(.glassProminent)
            } else {
                NavigationLink { QuizCreationChooserViewDeb() } label: { quizCreationDebugLabel }
                    .buttonStyle(.borderless)
            }
        }
    }

    private var quizCreationDebugLabel: some View {
        VStack(spacing: 16) {
            if #available(iOS 17.0, *) {
                Image(systemName: "battery.0percent")
                    .font(.system(size: 50))
            } else {
                Image("battery.0percent")
                    .font(.system(size: 50))
            }
            Text("0 percent battery")
                .font(.title.bold())
            Text("phon die")
                .font(.subheadline)
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 220)
        .background(.dmegreen)
    }

    private var trophyDebugCard: some View {
        Group {
            if #available(iOS 26.0, *) {
                NavigationLink { DebugTrophiesView(vm: vm) } label: { trophyDebugLabel }
                    .buttonStyle(.glassProminent)
            } else {
                NavigationLink { DebugTrophiesView(vm: vm) } label: { trophyDebugLabel }
                    .buttonStyle(.borderless)
            }
        }
    }

    private var trophyDebugLabel: some View {
        VStack(spacing: 16) {
            if #available(iOS 17.0, *) {
                Image(systemName: "battery.75percent")
                    .font(.system(size: 50))
            } else {
                Image("battery.75percent")
                    .font(.system(size: 50))
            }
            Text("75 percent battery")
                .font(.title.bold())
            Text("phon aliv")
                .font(.subheadline)
                .foregroundStyle(.black)
                .multilineTextAlignment(.center)
        }
        .padding(30)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 220)
        .background(.yellow)
    }

    // MARK: - Helpers

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func retiredRow(_ title: String, _ isOn: Bool) -> some View {
        Label(
            "\(title): \(isOn ? "On" : "Off")",
            systemImage: isOn ? "checkmark.circle.fill" : "xmark.circle.fill"
        )
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggleWithCaption(_ title: String, hint: String, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Toggle(title, isOn: isOn)
            caption(hint)
        }
    }

    @ViewBuilder
    private func buttonWithCaption(
        _ title: String,
        hint: String,
        style: some PrimitiveButtonStyle,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button(title, action: action)
                .buttonStyle(style)
            caption(hint)
        }
    }
}

// MARK: - Preview

struct DebugMeEverythingView_Previews: PreviewProvider {
    static var previews: some View {
        DebugMeEverythingView()
    }
}
