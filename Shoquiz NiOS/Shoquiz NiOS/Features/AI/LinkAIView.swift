//
//  LinkAIView.swift
//  LinkAIView
//
//  Created by kat on 11/9/26.
//

import SwiftUI
import CryptoKit

struct LinkAIView: View {
    @State private var promptText: String = ""
    @State private var copied = false
    @State private var loadFailed = false
    @State private var showShareSheet = false

    // Remembers the hash of the last prompt that was copied/shared
    @AppStorage("lastSentPromptHash") private var lastSentHash: String = ""
    @State private var isUpdate = false

    private let updatePrefix = """
    The Shoquiz prompt has been updated. Forget the previous Shoquiz prompt and memorize this new version instead:

    """

    private var currentHash: String {
        SHA256.hash(data: Data(promptText.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    // What actually gets copied/shared
    private var textToSend: String {
        isUpdate ? updatePrefix + promptText : promptText
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {

                VStack(alignment: .leading, spacing: 6) {
                    Text("Link your AI")
                        .font(.largeTitle.bold())
                    Text("Give your AI model the prompt below so it knows how to make content for this app.")
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 18) {
                    StepRow(number: 1,
                            title: "Copy the prompt",
                            detail: "Tap the button below to copy it to your clipboard.")
                    StepRow(number: 2,
                            title: "Send it to your AI model",
                            detail: "Open ChatGPT, Claude, Gemini or whichever AI you use, start a new chat, and paste the prompt as your first message.")
                    StepRow(number: 3,
                            title: "Tell it what you want",
                            detail: "Once it replies, describe what you'd like it to make for you.")
                    StepRow(number: 4,
                            title: "Bring it back here",
                            detail: "Save or share the file it gives you and open it in this app.")
                }

                if loadFailed {
                    Label("Couldn't load prompt.txt from the app bundle.",
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                } else {
                    if isUpdate {
                        Label("The prompt has been updated. Copy or share it again so your AI gets the new version.",
                              systemImage: "arrow.triangle.2.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.accentColor.opacity(0.15))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        copyPrompt()
                    } label: {
                        Label(copied ? "Copied!" : "Copy Prompt",
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    shareButton

                
                }
            }
            .padding()
        }
        .navigationTitle("Link Your AI")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadPrompt)
    }

    // MARK: - Share button (ShareLink on iOS 16+, UIActivityViewController on iOS 15)

    @ViewBuilder
    private var shareButton: some View {
        if #available(iOS 16.0, *) {
            ShareLink(item: textToSend) {
                Label("Share Prompt", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .simultaneousGesture(TapGesture().onEnded { recordSent() })
        } else {
            Button {
                recordSent()
                showShareSheet = true
            } label: {
                Label("Share Prompt", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .sheet(isPresented: $showShareSheet) {
                TextShareSheet(items: [textToSend])
            }
        }
    }

    // MARK: - Actions

    private func loadPrompt() {
        guard let url = Bundle.main.url(forResource: "prompt", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            loadFailed = true
            return
        }
        promptText = text
        loadFailed = false
        // Updated only if they've sent a prompt before AND it's different now
        isUpdate = !lastSentHash.isEmpty && lastSentHash != currentHash
    }

    private func recordSent() {
        lastSentHash = currentHash
    }

    private func copyPrompt() {
        UIPasteboard.general.string = textToSend
        recordSent()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        withAnimation { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            withAnimation { copied = false }
        }
    }
}

// MARK: - Step row

private struct StepRow: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.headline)
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.accentColor))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - iOS 15 share sheet fallback

struct TextShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - NavigationStack on iOS 16+, NavigationView on iOS 15

struct NavContainer<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack { content }
        } else {
            NavigationView { content }
                .navigationViewStyle(.stack)
        }
    }
}

#Preview {
    NavContainer { LinkAIView() }
}
