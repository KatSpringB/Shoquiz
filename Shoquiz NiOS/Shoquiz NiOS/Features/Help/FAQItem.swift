//
//  FAQItem.swift
//  FAQItem
//
//  Created by kat on 11/25/26.
//


import SwiftUI
import StoreKit

// MARK: - FAQ content (mirrors https://shoquiz.vercel.app/support.html)

struct FAQItem: Identifiable {
    let id = UUID()
    let question: String
    let answer: String   // supports Markdown links
}

struct FAQSection: Identifiable {
    let id = UUID()
    let title: String
    let items: [FAQItem]
}

enum FAQContent {
    static let supportEmail = "katspringb@icloud.com"

    static let sections: [FAQSection] = [
        FAQSection(title: "Getting started", items: [
            FAQItem(
                question: "What is Shoquiz?",
                answer: "Shoquiz is a studying app. You can build your own quizzes with the Maker, import study sets, organize everything in your library, export worksheets as PDF, and generate quizzes from your notes with the AI quiz generator."
            ),
            FAQItem(
                question: "Where are my quizzes stored?",
                answer: "On your device. Quizzes are saved as .shoquizn files in the app's Documents folder, and Shoquiz has no accounts. If you back up your device with iCloud or iTunes, your quizzes are included in that backup based on your Apple settings. See the [Privacy Policy](https://shoquiz.vercel.app/privacy.html) for details."
            ),
            FAQItem(
                question: "How do I make a quiz?",
                answer: "Open the Maker, add your questions and answers, and save. The quiz appears in your library. Questions can be typed answer, two choice, explain, fill in the blank, or HTML, and you can attach audio or video to a question."
            ),
            FAQItem(
                question: "How do I import a quiz or study set?",
                answer: "Use the import option in your library to choose a file. If a file won't load, make sure it is a supported format and try again. If it still fails, email us the file type and what happened."
            )
        ]),
        FAQSection(title: "Sharing and exporting", items: [
            FAQItem(
                question: "Can I export my quizzes?",
                answer: "Yes. You can export a quiz as a PDF worksheet, and Teacher tools include a converter for moving quizzes between formats such as Kahoot, Blooket, Shoquiz, Anki, and a playable website."
            ),
            FAQItem(
                question: "How do I send a quiz to someone nearby?",
                answer: "Sending is available in Teacher mode. Both devices need to be nearby, the sender picks the person by their display name, and the receiver must accept before anything is received. If devices can't see each other, check that Shoquiz has permission to use the local network in system Settings, and that both devices are on the same Wi-Fi network."
            ),
            FAQItem(
                question: "What is Classroom mode?",
                answer: "Classroom mode lets a teacher host a quiz on a shared screen (for example with AirPlay) while students join. Students get an invite to accept, and the teacher can save the quiz at the end."
            )
        ]),
        FAQSection(title: "AI features", items: [
            FAQItem(
                question: "How does the AI quiz generator work?",
                answer: "Choose an available AI model in Settings. Apple Foundation Models are available on supported devices from iOS 26; AFM 3 options are available from iOS 27. Advanced users can configure OpenAI, Gemini, or Anthropic with their own API key and model ID. Requests go directly to that provider, may incur charges, and are subject to the provider's data terms. API keys are stored in the device Keychain. Select No AI model to turn off AI features."
            ),
            FAQItem(
                question: "The AI features aren't available on my device.",
                answer: "Your configured cloud provider requires an internet connection and a valid API key and model ID. Apple Foundation Models require a supported device with Apple Intelligence turned on in system Settings. Choose an available model in Shoquiz Settings."
            )
        ]),
        FAQSection(title: "Privacy and telemetry", items: [
            FAQItem(
                question: "What data does Shoquiz collect?",
                answer: "Optional telemetry contains an anonymous install ID, experiment groups, high-level feature usage, and basic device and app version information. Separately, when you use a cloud AI provider, your prompt and selected study content are sent directly from the app to OpenAI, Anthropic, or Google using your API key. Your key is stored in the device Keychain. Apple Foundation Models use Apple's on-device or Private Cloud Compute service."
            ),
            FAQItem(
                question: "How do I turn telemetry off?",
                answer: "Open Settings in Shoquiz and switch telemetry off at any time. Shoquiz works the same either way. Full details are in the [Privacy Policy](https://shoquiz.vercel.app/privacy.html)."
            ),
            FAQItem(
                question: "How do I delete my telemetry data?",
                answer: "Email \(supportEmail) and ask for your data to be deleted. Telemetry events are kept for up to 7 days. Reinstalling the app gives you a new anonymous ID."
            )
        ]),
        FAQSection(title: "Troubleshooting", items: [
            FAQItem(
                question: "The app is acting strangely or a feature is missing.",
                answer: ShoquizBuildMode.isSideStore
                    ? "• Force quit Shoquiz and reopen it.\n• Install the latest Shoquiz build.\n• Restart your device.\n• Check that your device is on a supported version of iOS.\n\nIf the problem continues, email us with the details above."
                    : "• Force quit Shoquiz and reopen it.\n• Update to the latest version in the App Store.\n• Restart your device.\n• Check that your device is on a supported version of iOS.\n\nIf the problem continues, email us with the details above."
            ),
            FAQItem(
            question: "What iOS versions are supported?",
            answer: "• Main App: iOS 15\n• Full Screen Quizzes: iOS 16\n• Shoquiz+: iOS 16\n• Teacher/Clean/Simple Mode: iOS 16\n• Cloud AI models: iOS 16\n• Apple Foundation Models: iOS 26 on supported devices\n• AFM 3 options and Private Cloud Compute: iOS 27 on supported devices\n• CarPlay: iOS 26.4\n• Watch App: WatchOS 10"
        ),
            FAQItem(
                question: "Can I test new features early?",
                answer: "Yes. Join the [Shoquiz beta on TestFlight](https://testflight.apple.com/join/wffB5fqq). Beta builds may be unstable, and feedback sent through TestFlight or email is welcome."
            ),
            FAQItem(
                question: "Does Shoquiz work on Mac?",
                answer: "Yes, Shoquiz can run on Mac. On Mac, the app focuses on your quiz files, the Maker, and Teacher tools if Teacher mode is on."
            ),
            FAQItem(
                question: "Classic Library is showing outside of Classic Mode.",
                answer: "Please delete and reinstall the app."
            )
        ])
    ]
}

// MARK: - Help view

struct HelpView: View {
    @State private var refundMessage: String?
    @State private var isRefunding = false

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }

    private var mailURL: URL {
        URL(string: "mailto:\(FAQContent.supportEmail)?subject=Shoquiz%20Support")!
    }

    var body: some View {
        List {
            Section {
                Link(destination: mailURL) {
                    Label("Email Support", systemImage: "envelope")
                }
                if #available(iOS 16.0, *) {
                    if !ShoquizBuildMode.isSideStore { RateShoquizButton() }
                }
                #if !targetEnvironment(macCatalyst)
                if !ShoquizBuildMode.isSideStore {
                Button {
                    Task { await startRefund() }
                } label: {
                    HStack {
                        Label("Request a Refund", systemImage: "arrow.uturn.backward.circle")
                        if isRefunding {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isRefunding)
                }
                #endif
            } header: {
                Text("Contact")
            } footer: {
                Text("Reporting a bug? Include your device model, your iOS or macOS version, the Shoquiz version (\(appVersion)), what you expected, and what happened instead. A screenshot and/or crash log helps.")
            }

            ForEach(FAQContent.sections) { section in
                Section(section.title) {
                    ForEach(section.items) { item in
                        DisclosureGroup {
                            Text(LocalizedStringKey(item.answer))
                                .font(.callout)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 4)
                        } label: {
                            Text(item.question)
                                .font(.body)
                        }
                    }
                }
            }

            Section {
                Link("Privacy Policy", destination: URL(string: "https://shoquiz.vercel.app/privacy.html")!)
                Link("Age Suitability", destination: URL(string: "https://shoquiz.vercel.app/age.html")!)
                Link("Full support page", destination: URL(string: "https://shoquiz.vercel.app/support.html")!)
            }
        }
        .navigationTitle("Help")
        .alert("Refund", isPresented: Binding(
            get: { refundMessage != nil },
            set: { if !$0 { refundMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(refundMessage ?? "")
        }
    }

    // MARK: - Refund (StoreKit 2 beginRefundRequest)

    #if !targetEnvironment(macCatalyst)
    @MainActor
    private func startRefund() async {
        isRefunding = true
        defer { isRefunding = false }

        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive })
        else {
            refundMessage = "Couldn't open the refund screen. Try again."
            return
        }

        // Find the most recent verified Shoquiz+ purchase.
        // Note: StoreKit.Transaction, because SwiftUI also has a Transaction type.
        var latest: StoreKit.Transaction?
        for await result in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = result {
                if latest == nil || t.purchaseDate > latest!.purchaseDate {
                    latest = t
                }
            }
        }

        guard let transaction = latest else {
            refundMessage = "We couldn't find a Shoquiz+ purchase on this Apple Account."
            return
        }

        do {
            let status = try await transaction.beginRefundRequest(in: scene)
            switch status {
            case .success:
                refundMessage = "Your refund request was submitted. Apple will review it and email you."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            refundMessage = error.localizedDescription
        }
    }
    #endif
}

// MARK: - Rate button (RequestReviewAction, iOS 16+)

@available(iOS 16.0, *)
private struct RateShoquizButton: View {
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        Button {
            requestReview()
        } label: {
            Label("Rate Shoquiz", systemImage: "star")
        }
    }
}
