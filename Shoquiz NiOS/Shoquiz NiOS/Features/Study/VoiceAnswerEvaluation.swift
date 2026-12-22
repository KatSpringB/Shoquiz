//
//  VoiceAnswerEvaluation.swift
//  VoiceAnswerEvaluation
//
//  Created by kat on 9/7/26.
//

import SwiftUI
import Foundation
import AVFoundation
import Speech
import Combine

enum VoiceQuestionKind {
    case standard
    case blank
    case choice
    case explain
    case html
}

// MARK: - Voice AI Grading

private struct VoiceAnswerEvaluation: Decodable {
    let isCorrect: Bool
}

enum VoiceQuizAI {
    static func evaluate(
        question: String,
        acceptableAnswers: [String],
        studentAnswer: String,
        kind: VoiceQuestionKind = .standard,
        choices: [String] = []
    ) async -> Bool? {

        let kindRules: String
        switch kind {
        case .blank:
            kindRules = """

            This is a fill-in-the-blank question. The question shows a sentence
            with a blank (____). The student may say only the missing word or
            phrase, OR repeat the whole sentence with the blank filled in.
            Give credit if the word or phrase they supplied for the blank matches
            or is semantically equivalent to an acceptable answer.
            Ignore the surrounding sentence words when judging.
            """
        case .choice:
            kindRules = """

            This is a multiple-choice question. The question prompt includes
            the available options. The student may answer with the option's
            letter, the option text, or a spoken paraphrase of that option.
            Grade the selected option against the acceptable answers, not by
            requiring the student to repeat the option verbatim.
            """
        case .explain:
            kindRules = """

            This is an open-ended question asking the student to say something
            true. The reference answer is only ONE example of valid facts, not the
            only valid answer. Give credit if the student states something
            factually true and relevant to the topic, even if it is not mentioned
            in the reference answer. Reject statements that are false, unrelated,
            or too vague to be meaningful.
            """
        case .html:
            kindRules = """

            This question asks for an HTML or code response. The student answers
            aloud, so they may describe the code rather than recite exact syntax.
            Compare the answer with the requested behavior and reference example.
            Accept different valid implementations that meet the prompt's
            essential requirements. Reject descriptions that would not work or
            omit an essential behavior.
            """
        case .standard:
            kindRules = ""
        }

        let instructions = """
            You are grading an educational quiz.

            Determine whether the student's answer deserves credit.

            The student's answer does NOT need to use the same wording as
            an acceptable answer.

            Accept:
            - Correct answers expressed in different words.
            - Synonyms.
            - Different sentence structures.
            - Concise answers containing the essential information.
            - Minor spelling or grammar mistakes that do not change meaning.
            - Answers that are semantically equivalent to an acceptable answer.

            Reject:
            - Factually incorrect answers.
            - Answers that contradict the acceptable answers.
            - Unrelated answers.
            - Answers that are too vague to demonstrate knowledge.
            - Answers that merely repeat the question without answering it.

            For questions with multiple acceptable answers, accept a valid
            answer from that set unless the prompt explicitly asks for every
            answer or for multiple selections.

            Be reasonably forgiving about natural spoken language because
            the student's answer may have been produced by speech recognition.

            Do not require exact wording.

            Return only the structured evaluation.
            """ + kindRules

        let answersText = acceptableAnswers.isEmpty
            ? "(No reference answer was supplied.)"
            : acceptableAnswers.joined(separator: "\n")
        let choicesText = choices.enumerated().map { index, choice in
            "Option \(optionLabel(for: index)): \(choice)"
        }
        .joined(separator: "\n")
        let choicesSection = choicesText.isEmpty
            ? ""
            : "\nAvailable choices:\n\(choicesText)\n"

        let prompt = """
        Question:
        \(question)
        \(choicesSection)

        Acceptable/reference answers:
        \(answersText)

        Student's answer:
        \(studentAnswer)

        Decide whether the student's answer should receive credit.
        """

        do {
            let response = try await ShoquizAI.completeJSON(
                VoiceAnswerEvaluation.self,
                system: instructions,
                prompt: prompt
            )
            return response.isCorrect
        } catch {
            print("Voice quiz AI grading failed:", error)
            return nil
        }
    }

    private static func optionLabel(for index: Int) -> String {
        guard let scalar = UnicodeScalar(65 + index) else { return "\(index + 1)" }
        return String(Character(scalar))
    }
}

// MARK: - Speech Recognition

@MainActor
final class VoiceQuizSpeechRecognizer: NSObject, ObservableObject {

    @Published var transcript: String = ""
    @Published var isListening: Bool = false
    @Published var authorizationDenied: Bool = false
    @Published var errorMessage: String?

    private let audioEngine = AVAudioEngine()

    private var speechRecognizer: SFSpeechRecognizer?
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?

    override init() {
        super.init()

        speechRecognizer = SFSpeechRecognizer(
            locale: Locale.current
        )

        speechRecognizer?.delegate = self
    }

    func requestPermissions() async {

        let speechStatus = await withCheckedContinuation {
            (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in

            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }

        guard speechStatus == .authorized else {
            authorizationDenied = true
            errorMessage = "Speech recognition permission is required."
            return
        }

        let microphoneGranted: Bool

        if #available(iOS 17.0, *) {
            microphoneGranted =
                await AVAudioApplication.requestRecordPermission()
        } else {
            microphoneGranted =
                await withCheckedContinuation { continuation in
                    AVAudioSession.sharedInstance().requestRecordPermission { granted in
                        continuation.resume(returning: granted)
                    }
                }
        }

        guard microphoneGranted else {
            authorizationDenied = true
            errorMessage = "Microphone permission is required."
            return
        }

        authorizationDenied = false
        errorMessage = nil
    }

    /// Configures and activates the shared audio session for recording.
    /// Returns false (and sets errorMessage) if it couldn't be configured.
    private func activateRecordingSession() -> Bool {

        let session = AVAudioSession.sharedInstance()

        do {
            try session.setCategory(
                .playAndRecord,
                mode: .measurement,
                options: [.duckOthers, .defaultToSpeaker, .allowBluetooth]
            )
            try session.setActive(
                true,
                options: .notifyOthersOnDeactivation
            )
            return true
        } catch {
            errorMessage = "Couldn't set up audio: \(error.localizedDescription)"
            return false
        }
    }

    func startListening() {

        guard !isListening else {
            return
        }

        guard let speechRecognizer,
              speechRecognizer.isAvailable else {

            errorMessage =
                "Speech recognition is currently unavailable."

            return
        }

        stopListening()

        transcript = ""
        errorMessage = nil

        guard activateRecordingSession() else {
            return
        }

        let request =
            SFSpeechAudioBufferRecognitionRequest()

        request.shouldReportPartialResults = true

        recognitionRequest = request

        let inputNode =
            audioEngine.inputNode

        let recordingFormat =
            inputNode.outputFormat(
                forBus: 0
            )

        // On a real device this can briefly report 0 Hz / 0 channels
        // right after switching audio sessions. Installing a tap with
        // a degenerate format is a guaranteed crash, so bail out cleanly
        // instead of letting AVAudioEngine assert.
        guard recordingFormat.sampleRate > 0,
              recordingFormat.channelCount > 0 else {

            errorMessage = "Microphone is not ready yet. Try again in a moment."
            recognitionRequest = nil
            try? AVAudioSession.sharedInstance().setActive(false)
            return
        }

        inputNode.removeTap(
            onBus: 0
        )

        inputNode.installTap(
            onBus: 0,
            bufferSize: 1024,
            format: recordingFormat
        ) { [weak self] buffer, _ in

            self?.recognitionRequest?
                .append(buffer)
        }

        do {

            audioEngine.prepare()

            try audioEngine.start()

            isListening = true

            recognitionTask =
                speechRecognizer.recognitionTask(
                    with: request
                ) { [weak self] result, error in

                    Task { @MainActor in

                        guard let self else {
                            return
                        }

                        if let result {

                            self.transcript =
                                result.bestTranscription
                                    .formattedString
                        }

                        if let error {

                            let nsError = error as NSError

                            // "No speech detected" fires constantly and
                            // isn't a real error worth surfacing.
                            let isBenignSilence =
                                nsError.domain == "kAFAssistantErrorDomain" &&
                                nsError.code == 1110

                            if !isBenignSilence {
                                self.errorMessage =
                                    error.localizedDescription
                            }

                            self.stopListening()
                        }

                        if result?.isFinal == true {
                            self.stopListening()
                        }
                    }
                }

        } catch {

            errorMessage =
                error.localizedDescription

            stopListening()
        }
    }

    func stopListening() {

        guard isListening ||
              recognitionTask != nil ||
              recognitionRequest != nil
        else {
            return
        }

        audioEngine.stop()

        audioEngine.inputNode.removeTap(
            onBus: 0
        )

        recognitionRequest?.endAudio()

        recognitionTask?.cancel()

        recognitionRequest = nil
        recognitionTask = nil

        isListening = false

        try? AVAudioSession.sharedInstance().setActive(
            false,
            options: .notifyOthersOnDeactivation
        )
    }

    func clearTranscript() {
        transcript = ""
    }

    nonisolated func speechRecognizer(
        _ speechRecognizer: SFSpeechRecognizer,
        availabilityDidChange available: Bool
    ) {

        Task { @MainActor in

            if !available {

                self.errorMessage =
                    "Speech recognition is currently unavailable."
            }
        }
    }
}

extension VoiceQuizSpeechRecognizer:
    SFSpeechRecognizerDelegate {}

// MARK: - TTS

@MainActor
final class VoiceQuizSpeaker: NSObject, ObservableObject {

    private let synthesizer =
        AVSpeechSynthesizer()

    @Published var speaking = false

    override init() {
        super.init()

        synthesizer.delegate = self
    }

    func speak(_ text: String) {

        synthesizer.stopSpeaking(
            at: .immediate
        )

        // Make sure the session is set up for playback, not recording,
        // before we speak — otherwise this can fight with the mic session.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.duckOthers])
        try? session.setActive(true)

        let utterance =
            AVSpeechUtterance(
                string: text
            )

        utterance.rate =
            AVSpeechUtteranceDefaultSpeechRate

        utterance.pitchMultiplier = 1.0
        utterance.volume = 1.0

        if let language =
            AVSpeechSynthesisVoice(
                language: Locale.current.identifier
            ) {

            utterance.voice = language
        }

        if let voice = AVSpeechSynthesisVoice(identifier: "com.apple.voice.enhanced.en-US.Samantha") {
            utterance.voice = voice
        }
        
        speaking = true

        synthesizer.speak(
            utterance
        )
    }

    func stop() {

        synthesizer.stopSpeaking(
            at: .immediate
        )

        speaking = false
    }
}

extension VoiceQuizSpeaker:
    AVSpeechSynthesizerDelegate {

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {

        Task { @MainActor in
            self.speaking = false
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {

        Task { @MainActor in
            self.speaking = false
        }
    }
}

// MARK: - Voice Quiz View

struct VoiceQuizView: View {

    @ObservedObject var vm: ShoquizViewModel

    let onLeave: () -> Void

    @StateObject private var speech =
        VoiceQuizSpeechRecognizer()

    @StateObject private var speaker =
        VoiceQuizSpeaker()

    @State private var answerText = ""

    @State private var isGrading = false

    @State private var aiUnavailable = false

    @State private var hasStarted = false

    @FocusState private var answerFocused: Bool

    var body: some View {

        ZStack {

            backgroundGradient

            Group {

                if aiUnavailable || !ShoquizAI.isAvailable {
                    unavailableView
                } else if vm.quizFinished {
                    resultsView
                } else if !hasStarted {
                    startView
                } else {
                    questionView
                }
            }
        }
        .task {

            await speech.requestPermissions()
            if !ShoquizAI.isAvailable { aiUnavailable = true }
        }
        .onDisappear {

            speech.stopListening()
            speaker.stop()
        }
    }

    // MARK: Background

    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color.accentColor.opacity(0.16),
                Color(.systemBackground)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    // MARK: Start

    private var startView: some View {

        VStack(spacing: 24) {

            Spacer()

            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.15))
                    .frame(width: 140, height: 140)

                Image(systemName: "waveform.circle.fill")
                    .font(.system(size: 84))
                    .foregroundStyle(.tint)
            }

            VStack(spacing: 8) {

                Text("Voice Quiz")
                    .font(.largeTitle.bold())

                Text(
                    "\(vm.questions.count) question\(vm.questions.count == 1 ? "" : "s")"
                )
                .font(.title3)
                .foregroundStyle(.secondary)
            }

            Text(
                "I'll read each question aloud. Type your answer or tap the microphone and speak."
            )
            .font(.subheadline)
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 36)

            if speech.authorizationDenied {

                Label(
                    speech.errorMessage ??
                    "Microphone and speech recognition permission is required.",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.footnote)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            }

            Spacer()

            if #available(iOS 26.0, *) {
                Button {
                    
                    startVoiceQuiz()
                    
                } label: {
                    
                    Label(
                        "Start Voice Quiz",
                        systemImage: "play.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 24)
            } else {
                Button {
                    
                    startVoiceQuiz()
                    
                } label: {
                    
                    Label(
                        "Start Voice Quiz",
                        systemImage: "play.fill"
                    )
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 24)            }
        }
    }

    // MARK: Question

    private var questionView: some View {

        VStack(spacing: 18) {

            progressHeader
                .padding(.top, 8)

            Spacer(minLength: 8)

            if vm.currentIndex < vm.questions.count {

                let (key, question) =
                    vm.questions[vm.currentIndex]

                VStack(spacing: 20) {

                    speakerIcon

                    Text(displayText(for: question, key: key))
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .fixedSize(horizontal: false, vertical: true)

                    Group {
                        if #available(iOS 26.0, *) {
                            Button {
                                speakCurrentQuestion()
                            } label: {
                                Label(
                                    speaker.speaking
                                    ? "Speaking..."
                                    : "Read Question Again",
                                    systemImage:
                                        speaker.speaking
                                    ? "speaker.wave.3.fill"
                                    : "speaker.wave.2.fill"
                                )
                                .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.glass)
                            .tint(.secondary)
                        } else {
                            Button {
                                speakCurrentQuestion()
                            } label: {
                                Label(
                                    speaker.speaking
                                    ? "Speaking..."
                                    : "Read Question Again",
                                    systemImage:
                                        speaker.speaking
                                    ? "speaker.wave.3.fill"
                                    : "speaker.wave.2.fill"
                                )
                                .font(.subheadline.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.secondary)
                        }
                    }
                    .disabled(speaker.speaking)
                }
                .padding(.vertical, 20)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity)
                .background(
                    .thinMaterial,
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                )
                .padding(.horizontal)

                Spacer(minLength: 8)

                answerArea

                if !speech.errorMessage.isNilOrEmpty {

                    Label(
                        speech.errorMessage!,
                        systemImage: "exclamationmark.circle"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
                }

                submitButton
            }
        }
        .padding(.vertical)
    }

    private var speakerIcon: some View {
        ZStack {
            Circle()
                .fill(Color.accentColor.opacity(speaker.speaking ? 0.18 : 0.1))
                .frame(width: 64, height: 64)
                .animation(.easeInOut(duration: 0.3), value: speaker.speaking)

            if #available(iOS 17.0, *) {
                Image(
                    systemName:
                        speaker.speaking
                    ? "speaker.wave.3.fill"
                    : "speaker.wave.2.fill"
                )
                .font(.system(size: 26))
                .foregroundStyle(.tint)
                .symbolEffect(
                    .pulse,
                    isActive: speaker.speaking
                )
            } else {
                Image(
                    systemName:
                        speaker.speaking
                    ? "speaker.wave.3.fill"
                    : "speaker.wave.2.fill"
                )
                .font(.system(size: 26))
                .foregroundStyle(.tint)
            }
        }
    }

    // MARK: Progress

    private var progressHeader: some View {

        VStack(spacing: 8) {

            HStack {

                Text(
                    "Question \(min(vm.currentIndex + 1, vm.questions.count)) of \(vm.questions.count)"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)

                Spacer()
            }

            GeometryReader { geo in

                ZStack(alignment: .leading) {

                    Capsule()
                        .fill(.tertiary)

                    Capsule()
                        .fill(.tint)
                        .frame(
                            width:
                                geo.size.width *
                                (
                                    vm.questions.isEmpty
                                    ? 0
                                    : Double(vm.currentIndex) /
                                      Double(vm.questions.count)
                                )
                        )
                        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: vm.currentIndex)
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal)
    }

    // MARK: Answer

    private var answerArea: some View {

        VStack(spacing: 14) {

            if #available(iOS 16.0, *) {
                TextField(
                    "Type your answer...",
                    text: $answerText,
                    axis: .vertical
                )
                .textFieldStyle(.plain)
                .lineLimit(3...6)
                .padding(12)
                .background(
                    .thinMaterial,
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .focused($answerFocused)
                .padding(.horizontal)
                .onChange(of: speech.transcript) { newValue in
                    // Mirror the live transcript into the text field while
                    // listening, so the person can see it working in real time.
                    if speech.isListening {
                        answerText = newValue
                    }
                }
            } else {
                // Fallback on earlier versions
            }

            HStack(spacing: 16) {

                Button {

                    toggleListening()

                } label: {

                    ZStack {
                        Circle()
                            .fill(
                                speech.isListening
                                ? Color.red.opacity(0.15)
                                : Color.accentColor.opacity(0.12)
                            )
                            .frame(width: 60, height: 60)

                        Image(
                            systemName:
                                speech.isListening
                                ? "stop.fill"
                                : "mic.fill"
                        )
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(
                            speech.isListening ? .red : Color.accentColor
                        )
                    }
                }
                .buttonStyle(.plain)
                .scaleEffect(speech.isListening ? 1.05 : 1.0)
                .animation(
                    speech.isListening
                        ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true)
                        : .easeInOut(duration: 0.2),
                    value: speech.isListening
                )

                VStack(
                    alignment: .leading,
                    spacing: 3
                ) {

                    Text(
                        speech.isListening
                        ? "Listening..."
                        : "Speak your answer"
                    )
                    .font(.headline)

                    Text(
                        speech.isListening
                        ? "Tap the microphone when you're finished."
                        : "Or type your answer above."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()
            }
            .padding(.horizontal)

            if !speech.transcript.isEmpty {

                VStack(
                    alignment: .leading,
                    spacing: 6
                ) {

                    Label("Heard", systemImage: "waveform")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)

                    Text(speech.transcript)
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                }
                .padding()
                .background(
                    .thinMaterial,
                    in: RoundedRectangle(
                        cornerRadius: 16
                    )
                )
                .padding(.horizontal)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: speech.transcript.isEmpty)
    }

    // MARK: Submit

    private var submitButton: some View {

        Button {

            submitAnswer()

        } label: {

            HStack {

                if isGrading {

                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                }

                Text(
                    isGrading
                    ? "Grading..."
                    : "Submit Answer"
                )
                .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
        }
        .modifier(VoiceSubmitButtonStyle())
        .controlSize(.large)
        .padding(.horizontal, 32)
        .padding(.bottom, 12)
        .disabled(
            isGrading ||
            answerText
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                .isEmpty
        )
    }
    // MARK: Results

    private var resultsView: some View {

        VStack(spacing: 0) {

            ScrollView {

                VStack(spacing: 18) {

                    ZStack {
                        Circle()
                            .fill(
                                scorePercentage >= 0.8
                                ? Color.green.opacity(0.15)
                                : Color.accentColor.opacity(0.12)
                            )
                            .frame(width: 110, height: 110)

                        Image(
                            systemName:
                                scorePercentage >= 0.8
                                ? "checkmark.circle.fill"
                                : "chart.bar.fill"
                        )
                        .font(.system(size: 54))
                        .foregroundStyle(
                            scorePercentage >= 0.8 ? .green : Color.accentColor                        )
                    }
                    .padding(.top, 24)

                    Text("Voice Quiz Complete")
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)

                    VStack(spacing: 2) {

                        Text(
                            "\(Int((scorePercentage * 100).rounded()))%"
                        )
                        .font(.system(size: 52, weight: .bold, design: .rounded))

                        Text(
                            "\(correctCount) of \(vm.results.count) correct"
                        )
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 12) {

                        ForEach(vm.results) { result in

                            VStack(
                                alignment: .leading,
                                spacing: 8
                            ) {

                                HStack(alignment: .top) {

                                    Image(
                                        systemName:
                                            result.isCorrect
                                            ? "checkmark.circle.fill"
                                            : "xmark.circle.fill"
                                    )
                                    .foregroundStyle(
                                        result.isCorrect
                                        ? .green
                                        : .red
                                    )

                                    Text(result.question)
                                        .font(.headline)

                                    Spacer()
                                }

                                Text(
                                    "Your answer: \(result.userAnswer)"
                                )
                                .font(.subheadline)
                                .foregroundStyle(.primary)

                                if !result.isCorrect {

                                    Text(
                                        "Correct: \(result.correctAnswers.joined(separator: ", "))"
                                    )
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                }
                            }
                            .frame(
                                maxWidth: .infinity,
                                alignment: .leading
                            )
                            .padding()
                            .background(
                                .thinMaterial,
                                in: RoundedRectangle(
                                    cornerRadius: 18
                                )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 18)
                                    .strokeBorder(
                                        result.isCorrect
                                            ? Color.green.opacity(0.25)
                                            : Color.red.opacity(0.25),
                                        lineWidth: 1
                                    )
                            )
                        }
                    }
                }
                .padding()
            }

            if #available(iOS 26.0, *) {
                Button {
                    
                    onLeave()
                    
                } label: {
                    
                    Text("Leave")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
            } else {
                Button {
                    
                    onLeave()
                    
                } label: {
                    
                    Text("Leave")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
            }
        }
    }

    private var correctCount: Int {
        vm.results.filter(\.isCorrect).count
    }

    private var scorePercentage: Double {

        guard !vm.results.isEmpty else {
            return 0
        }

        return Double(correctCount) /
               Double(vm.results.count)
    }

    // MARK: Unavailable

    private var unavailableView: some View {

        VStack(spacing: 18) {

            Spacer()

            ZStack {
                Circle()
                    .fill(Color.secondary.opacity(0.1))
                    .frame(width: 120, height: 120)

                Image(
                    systemName:
                        "apple.intelligence.badge.xmark"
                )
                .font(.system(size: 54))
                .foregroundStyle(.secondary)
            }

            Text("Voice Quiz Unavailable")
                .font(.title.bold())

            Text("Voice Quiz needs an available model. Check your internet connection or choose another model in Settings.")
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 30)

            Spacer()

            if #available(iOS 26.0, *) {
                Button("Leave") {
                    onLeave()
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .padding(.bottom, 24)
            } else {
                Button("Leave") {
                    onLeave()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.bottom, 24)            }
        }
    }

    // MARK: Actions

    private func kind(of question: Question) -> VoiceQuestionKind {
        let types = question.type.map { $0.lowercased() }
        if types.contains(where: { $0.contains("blank") }) { return .blank }
        if types.contains(where: { $0.contains("choice") }) { return .choice }
        if types.contains(where: { $0.contains("explain") }) { return .explain }
        if types.contains(where: { $0.contains("html") }) { return .html }
        return .standard
    }

    /// Text shown on screen and sent to the grader.
    private func displayText(for question: Question, key: String) -> String {
        if kind(of: question) == .blank {
            let start = (question.start ?? []).first ?? ""
            let end = (question.end ?? []).first ?? ""
            let sentence = "\(start) _____ \(end)"
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return sentence == "_____" ? key : sentence
        }
        return question.prompts.first ?? key
    }

    /// Text read aloud (the blank becomes the word "blank").
    private func spokenText(for question: Question, key: String) -> String {
        displayText(for: question, key: key)
            .replacingOccurrences(of: "_____", with: ", blank, ")
    }

    private func startVoiceQuiz() {

        vm.reset()

        vm.startQuiz()

        hasStarted = true

        DispatchQueue.main.asyncAfter(
            deadline: .now() + 0.4
        ) {

            speakCurrentQuestion()
        }
    }

    private func speakCurrentQuestion() {

        guard vm.currentIndex < vm.questions.count else {
            return
        }

        speech.clearTranscript()

        let (key, question) =
            vm.questions[vm.currentIndex]

        speaker.speak(spokenText(for: question, key: key))
    }

    private func toggleListening() {

        if speech.isListening {

            speech.stopListening()

            if !speech.transcript.isEmpty {

                answerText =
                    speech.transcript
            }

        } else {

            // Don't record while the question is still being read aloud —
            // it fights over the shared audio session and sounds bad.
            speaker.stop()

            answerFocused = false

            speech.startListening()
        }
    }

    private func submitAnswer() {

        guard
            !isGrading,
            vm.currentIndex < vm.questions.count
        else {
            return
        }

        speech.stopListening()
        speaker.stop()

        let answer =
            answerText
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

        guard !answer.isEmpty else {
            return
        }

        isGrading = true

        let (questionKey, question) =
            vm.questions[vm.currentIndex]

        let questionText =
            displayText(for: question, key: questionKey)

        let questionKind = kind(of: question)

        let acceptableAnswers =
            voiceAcceptableAnswers(for: question)

        let deckName =
            vm.selectedFile?.lastPathComponent
            ?? "unknown"

        Task {

            let evaluation: Bool?

            if ShoquizAI.isAvailable {

                evaluation =
                    await VoiceQuizAI.evaluate(
                        question: questionText,
                        acceptableAnswers: acceptableAnswers,
                        studentAnswer: answer,
                        kind: questionKind,
                        choices: voiceChoices(for: question)
                    )

            } else {

                evaluation = nil
            }

            await MainActor.run {

                guard let isCorrect = evaluation else {

                    isGrading = false
                    aiUnavailable = true
                    return
                }

              

                vm.results.append(
                    QuizResult(
                        question: questionKey,
                        userAnswer: answer,
                        correctAnswers:
                            acceptableAnswers,
                        isCorrect: isCorrect,
                        type: question.type
                    )
                )

                answerText = ""
                speech.clearTranscript()

                vm.currentIndex += 1

                isGrading = false

                if vm.currentIndex >= vm.questions.count {

                    vm.quizActive = false
                    vm.quizFinished = true

                    awardVoiceQuizPoints()
                } else {

                    DispatchQueue.main.asyncAfter(
                        deadline: .now() + 0.35
                    ) {

                        speakCurrentQuestion()
                    }
                }
            }
        }
    }

    private func voiceAcceptableAnswers(
        for question: Question
    ) -> [String] {

        // Fill-in-the-blank questions use their blank answers.
        if kind(of: question) == .blank,
           let blanks = question.blank,
           !blanks.isEmpty {

            return blanks
        }

        // Typed / explain questions use their reference answers.
        if let answers = question.answers,
           !answers.isEmpty {

            return answers
        }

        if let references = question.refrence,
           !references.isEmpty {

            return references
        }

        // Multiple-choice questions use checkanswers.
        if let checkanswers = question.checkanswers {

            return checkanswers.flatMap { value in

                value
                    .split(separator: ",")
                    .map {
                        $0.trimmingCharacters(
                            in: .whitespacesAndNewlines
                        )
                    }
            }
        }

        return []
    }

    private func voiceChoices(for question: Question) -> [String] {
        guard kind(of: question) == .choice else { return [] }

        let correctAnswers = voiceAcceptableAnswers(for: question)
        let wrongAnswers = (question.wronganswers ?? []).flatMap { value in
            value.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        var seen = Set<String>()
        return (correctAnswers + wrongAnswers).filter { answer in
            let normalized = answer.folding(
                options: [.diacriticInsensitive, .caseInsensitive],
                locale: .current
            )
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
            return !normalized.isEmpty && seen.insert(normalized).inserted
        }
    }

    private func awardVoiceQuizPoints() {

        guard !vm.results.isEmpty else {
            return
        }

        let correct =
            vm.results.filter(\.isCorrect).count

        let total =
            vm.results.count

        let score =
            Double(correct) /
            Double(total)

        let earned =
            max(
                1,
                Int(
                    (score * 100)
                        .rounded()
                )
            )

        vm.addQuizPoints(earned)
    }
}

// MARK: - Helpers

private extension Optional where Wrapped == String {

    var isNilOrEmpty: Bool {

        guard let self else {
            return true
        }

        return self.isEmpty
    }
}

private struct VoiceSubmitButtonStyle: ViewModifier {

    @ViewBuilder
    func body(content: Content) -> some View {

        if #available(iOS 26.0, *) {

            content
                .buttonStyle(.glassProminent)

        } else {

            content
                .buttonStyle(.borderedProminent)
        }
    }
}

#Preview {
    VoiceQuizView(
        vm: ShoquizViewModel(),
        onLeave: {}
    )
}
