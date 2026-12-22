//
//  QuizCreationChooserView deb.swift
//  QuizCreationChooserView deb
//
//  Created by kat on 6/12/26.
//
import SwiftUI

struct QuizCreationChooserViewDeb: View {
    @AppStorage("AB_makerredesign") private var makerredesign: Bool = false
    @AppStorage("AB_scannerredesign") private var useRedesign: Bool = false
    @AppStorage("linkAICardDismissed") private var linkAICardDismissed: Bool = false
    @AppStorage("shoquiz.customQuestionFormats.v1") private var customQuestionFormatsJSON = "[]"
    @State private var linkCardOffset: CGFloat = 0
    @State private var showQuestionFormatLibrary = false
    var libraryBackgroundActive: Bool = false

    private var customQuestionFormats: [CustomQuestionFormat] {
        guard let data = customQuestionFormatsJSON.data(using: .utf8),
              let formats = try? JSONDecoder().decode([CustomQuestionFormat].self, from: data) else {
            return []
        }
        return formats
    }

    private var customQuestionFormatsBinding: Binding<[CustomQuestionFormat]> {
        Binding(
            get: { customQuestionFormats },
            set: { formats in
                guard let data = try? JSONEncoder().encode(formats),
                      let json = String(data: data, encoding: .utf8) else { return }
                customQuestionFormatsJSON = json
            }
        )
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                NavigationStack {
                    content
                        .navigationTitle("")
                }
            } else {
                NavigationView {
                    content
                                                .navigationTitle("")
                }
                .navigationViewStyle(.stack)
            }
        }
    }

    private func restoreLinkAICard() {
        linkCardOffset = 0
        withAnimation {
            linkAICardDismissed = false
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 20) {
                Text("Create a Quiz")
                    .font(.largeTitle.bold())
                    .padding(.top)

                Text("Choose how you want to make your quiz.")
                    .foregroundStyle(.secondary)

                // AI Quiz (when the selected model is available)
                #if !targetEnvironment(macCatalyst)
                if #available(iOS 16.0, *), ShoquizAI.isAvailable {
                    NavigationLink {
                        WorksheetScannerView()
                    } label: {
                        VStack(spacing: 16) {
                            Image(systemName: "apple.intelligence")
                                .font(.system(size: 50))
                                .foregroundStyle(.white)

                            Text("AI Quiz")
                                .font(.title.bold())
                                .foregroundStyle(.white)

                            Text(
                                "Generate quizzes from worksheets, notes, and documents using your selected AI model."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        }
                        .padding(30)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 220)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 126 / 255, green: 204 / 255, blue: 236 / 255),
                                    Color(red: 251 / 255, green: 173 / 255, blue: 39 / 255),
                                    Color(red: 228 / 255, green: 151 / 255, blue: 253 / 255),
                                    Color(red: 254 / 255, green: 57 / 255, blue: 106 / 255)
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: 30,
                                style: .continuous
                            )
                        )
                    }
                    .buttonStyle(.plain)
                }
                #endif

                // Link AI (shows on every device, swipe it away to dismiss, press R to bring it back)
                if !linkAICardDismissed {
                    NavigationLink {
                        LinkAIView()
                    } label: {
                        VStack(spacing: 16) {
                            Image(systemName: "link")
                                .font(.system(size: 50))
                                .foregroundStyle(.white)

                            Text("Link AI")
                                .font(.title.bold())
                                .foregroundStyle(.white)

                            Text(
                                "Link an AI to generate quizzes for you."
                            )
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                            Text("Swipe to dismiss")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.7))
                        }
                        .padding(30)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 220)
                        .background(
                            LinearGradient(
                                colors: [
                                    Color(red: 120 / 255, green: 90 / 255, blue: 255 / 255),
                                    Color(red: 200 / 255, green: 70 / 255, blue: 200 / 255)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(
                            RoundedRectangle(
                                cornerRadius: 30,
                                style: .continuous
                            )
                        )
                    }
                    .buttonStyle(.plain)
                    .offset(x: linkCardOffset)
                    .opacity(1 - min(abs(linkCardOffset) / 300, 0.8))
                    .simultaneousGesture(
                        DragGesture(minimumDistance: 20)
                            .onChanged { value in
                                // Only react to mostly-horizontal drags so scrolling still works
                                if abs(value.translation.width) > abs(value.translation.height) {
                                    linkCardOffset = value.translation.width
                                }
                            }
                            .onEnded { value in
                                if abs(value.translation.width) > 100 {
                                    let direction: CGFloat = value.translation.width > 0 ? 1 : -1
                                    withAnimation(.easeOut(duration: 0.25)) {
                                        linkCardOffset = direction * 600
                                    }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                        withAnimation {
                                            linkAICardDismissed = true
                                        }
                                        linkCardOffset = 0
                                    }
                                } else {
                                    withAnimation(.spring()) {
                                        linkCardOffset = 0
                                    }
                                }
                            }
                    )
                    .transition(.opacity.combined(with: .scale))
                }

                // Manual Quiz
                NavigationLink {
                        QuizMakerView(libraryBackgroundActive: libraryBackgroundActive)
                } label: {
                    VStack(spacing: 16) {
                        Image(systemName: "hammer.fill")
                            .font(.system(size: 50))

                        Text("Manual Quiz")
                            .font(.title.bold())

                        Text(
                            "Create your own questions and answers by hand."
                        )
                        .font(.subheadline)
                        .foregroundStyle(.black)
                        .multilineTextAlignment(.center)
                    }
                    .padding(30)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 220)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 20 / 255, green: 196 / 255, blue: 252 / 255),
                                Color(red: 24 / 255, green: 110 / 255, blue: 250 / 255)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: 30,
                            style: .continuous
                        )
                    )
                }
                .buttonStyle(.plain)

                Button {
                    showQuestionFormatLibrary = true
                } label: {
                    VStack(spacing: 14) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 44))
                            .foregroundStyle(.white)

                        Text("Custom Question Formats")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text("Design reusable layouts and response rules for your quizzes.")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text(customQuestionFormats.isEmpty
                             ? "Create your first format"
                             : "\(customQuestionFormats.count) saved \(customQuestionFormats.count == 1 ? "format" : "formats")")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.8))
                    }
                    .padding(26)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 200)
                    .background(
                        LinearGradient(
                            colors: [
                                Color(red: 84 / 255, green: 110 / 255, blue: 255 / 255),
                                Color(red: 126 / 255, green: 76 / 255, blue: 210 / 255)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: 30,
                            style: .continuous
                        )
                    )
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your saved question formats.")
            }
            .padding()
        }
        // Hidden button that listens for the R key (no modifiers) to restore the Link AI card
        .background(
            Button("Restore Link AI Card") {
                restoreLinkAICard()
            }
            .keyboardShortcut("r", modifiers: [])
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        )
        .sheet(isPresented: $showQuestionFormatLibrary) {
            CustomQuestionFormatLibraryView(formats: customQuestionFormatsBinding)
        }
    }
}

struct QuizCreationChooserViewDeb_Previews: PreviewProvider {
    static var previews: some View {
        QuizCreationChooserViewDeb()
    }
}
