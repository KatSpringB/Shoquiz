//
//  CarPlayVoiceQuizCoordinator.swift
//  CarPlayVoiceQuizCoordinator
//
//  Created by kat on 11/22/26.
//

#if os(iOS) && !targetEnvironment(macCatalyst)
import AVFoundation
import CarPlay
import Speech
import SwiftUI
import UIKit

@available(iOS 26.4, *)
@MainActor
final class CarPlayVoiceQuizCoordinator: NSObject, CPInterfaceControllerDelegate, AVSpeechSynthesizerDelegate {
    private let interfaceController: CPInterfaceController
    private let audioEngine = AVAudioEngine()
    private let speechSynthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale.current)

    private var isInputTapInstalled = false
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var audioCaptureAttemptIdentifier: UUID?
    private var answerTimeout: Task<Void, Never>?
    private var answerFinalizationTimeout: Task<Void, Never>?
    private var activeRecognitionSegmentID: UUID?
    private var currentAnswerSegmentTranscript = ""
    private var completedAnswerSegments: [String] = []
    private var isFinalizingAnswer = false
    private var pendingSpeechCompletion: (() -> Void)?
    private var pendingSpeechIdentifier: ObjectIdentifier?
    private var listTemplate: CPListTemplate?
    private var voiceTemplate: CPVoiceControlTemplate?
    private var endButton: CPBarButton?
    private var muteButton: CPBarButton?
    private var currentQuiz: CarPlayQuiz?
    private var quizSessionIdentifier = UUID()
    private var currentQuestionIndex = 0
    private var correctAnswerCount = 0
    private var gradedQuestionCount = 0
    private var phase: CarPlayVoicePhase = .ready
    private var isMuted = false

    init(interfaceController: CPInterfaceController) {
        self.interfaceController = interfaceController
        super.init()
        self.interfaceController.delegate = self
        speechSynthesizer.delegate = self
    }

    func presentHome() {
        clearQuizSession()
        listTemplate = nil

        let template = makeVoiceTemplate()
        voiceTemplate = template
        transition(to: .ready)
        interfaceController.setRootTemplate(template, animated: false) { _, _ in }
    }

    private func openQuizPicker() {
        if let listTemplate, interfaceController.topTemplate === listTemplate {
            return
        }

        if currentQuiz != nil {
            clearQuizSession()
        }

        let quizzes = CarPlayQuizLibrary.availableQuizzes()
        var items = quizzes.map { quiz in
            let item = CPListItem(
                text: quiz.title,
                detailText: String(localized: "\(quiz.questions.count) questions")
            )
            item.handler = { [weak self] _, completion in
                completion()
                self?.select(quiz: quiz)
            }
            return item
        }

        if items.isEmpty {
            items = [CPListItem(
                text: String(localized: "No quizzes found"),
                detailText: String(localized: "Add a quiz to Shoquiz before using CarPlay.")
            )]
        }

        let template = CPListTemplate(
            title: String(localized: "Load Quiz"),
            sections: [CPListSection(items: items)]
        )
        listTemplate = template
        interfaceController.pushTemplate(template, animated: true) { [weak self] succeeded, _ in
            if !succeeded {
                self?.listTemplate = nil
            }
        }
    }

    func disconnect() {
        clearQuizSession()
        listTemplate = nil
        voiceTemplate = nil
        endButton = nil
        muteButton = nil
        if interfaceController.delegate === self {
            interfaceController.delegate = nil
        }
    }

    func templateDidDisappear(_ aTemplate: CPTemplate, animated: Bool) {
        guard let voiceTemplate,
              aTemplate === voiceTemplate,
              currentQuiz != nil else { return }

        clearQuizSession()
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didFinish utterance: AVSpeechUtterance
    ) {
        let identifier = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            self?.finishCurrentUtterance(identifier)
        }
    }

    nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer,
        didCancel utterance: AVSpeechUtterance
    ) {
        let identifier = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            self?.finishCurrentUtterance(identifier)
        }
    }

    private func select(quiz: CarPlayQuiz) {
        interfaceController.popToRootTemplate(animated: true) { [weak self] succeeded, _ in
            guard let self, let voiceTemplate = self.voiceTemplate else { return }
            self.listTemplate = nil
            guard succeeded || self.interfaceController.topTemplate === voiceTemplate else { return }
            self.start(quiz: quiz)
        }
    }

    private func start(quiz: CarPlayQuiz) {
        guard currentQuiz == nil, voiceTemplate != nil else { return }
        currentQuiz = quiz
        quizSessionIdentifier = UUID()
        currentQuestionIndex = 0
        correctAnswerCount = 0
        gradedQuestionCount = 0
        isMuted = false
        updateNavigationButtons()
        CarPlayVoiceStatusCenter.shared.beginSession(title: quiz.title)
        transition(to: .ready)
        Task { await prepareAndStartQuiz() }
    }

    private func makeVoiceTemplate() -> CPVoiceControlTemplate {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        let symbol = voiceSymbolImage()
        let stillImage = symbol
        let speakingImage = reduceMotion ? stillImage : speakingVoiceMarkImage() ?? stillImage
        let breathingImage = reduceMotion ? symbol : breathingSymbolImage(from: symbol)

        let states = [
            CPVoiceControlState(
                identifier: CarPlayVoicePhase.ready.rawValue,
                titleVariants: [String(localized: "Load a quiz to begin"), String(localized: "Choose a quiz")],
                image: stillImage,
                repeats: false
            ),
            CPVoiceControlState(
                identifier: CarPlayVoicePhase.speaking.rawValue,
                titleVariants: [String(localized: "Shoquiz is speaking"), String(localized: "Speaking")],
                image: speakingImage,
                repeats: !reduceMotion
            ),
            CPVoiceControlState(
                identifier: CarPlayVoicePhase.listening.rawValue,
                titleVariants: [String(localized: "Listening for your answer"), String(localized: "Listening")],
                image: stillImage,
                repeats: false
            ),
            CPVoiceControlState(
                identifier: CarPlayVoicePhase.thinking.rawValue,
                titleVariants: [String(localized: "Checking your answer"), String(localized: "Thinking")],
                image: breathingImage,
                repeats: !reduceMotion
            ),
            CPVoiceControlState(
                identifier: CarPlayVoicePhase.muted.rawValue,
                titleVariants: [String(localized: "Microphone muted"), String(localized: "Muted")],
                image: stillImage,
                repeats: false
            )
        ]

        let template = CPVoiceControlTemplate(voiceControlStates: states)
        let endButton = CPBarButton(title: String(localized: "End")) { [weak self] _ in
            self?.endCurrentQuiz()
        }
        let loadQuizButton = CPBarButton(title: String(localized: "Load Quiz")) { [weak self] _ in
            self?.openQuizPicker()
        }
        let muteButton = CPBarButton(title: String(localized: "Mute")) { [weak self] _ in
            self?.toggleMute()
        }

        self.endButton = endButton
        self.muteButton = muteButton
        template.leadingNavigationBarButtons = [endButton, loadQuizButton]
        template.trailingNavigationBarButtons = [muteButton]
        updateNavigationButtons()
        return template
    }

    private func voiceSymbolImage() -> UIImage? {
        renderedVoiceMark(stage: .complete)
            ?? UIImage(named: "sparkles.bubble.left.fill")?.withTintColor(.systemBlue, renderingMode: .alwaysOriginal)
            ?? UIImage(systemName: "waveform")?.withTintColor(.systemBlue, renderingMode: .alwaysOriginal)
    }

    private func speakingVoiceMarkImage() -> UIImage? {
        let stages: [CarPlayVoiceMarkStage] = [
            .init(topSparkleOpacity: 0, mainSparkleOpacity: 0, sideSparkleOpacity: 0, bubbleScale: 0.94,
                  topSparkleScale: 0.72, mainSparkleScale: 0.72, sideSparkleScale: 0.72),
            .init(topSparkleOpacity: 0, mainSparkleOpacity: 0, sideSparkleOpacity: 0, bubbleScale: 0.98,
                  topSparkleScale: 0.82, mainSparkleScale: 0.82, sideSparkleScale: 0.82),
            .init(topSparkleOpacity: 0.42, mainSparkleOpacity: 0, sideSparkleOpacity: 0,
                  topSparkleScale: 0.86, mainSparkleScale: 0.76, sideSparkleScale: 0.76),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 0, sideSparkleOpacity: 0,
                  topSparkleScale: 1, mainSparkleScale: 0.82, sideSparkleScale: 0.82),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 0.34, sideSparkleOpacity: 0,
                  mainSparkleScale: 0.84, sideSparkleScale: 0.78),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 0.76, sideSparkleOpacity: 0.18,
                  mainSparkleScale: 0.94, sideSparkleScale: 0.84),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 1, sideSparkleOpacity: 0.68,
                  bubbleScale: 1.015, sideSparkleScale: 0.94),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 1, sideSparkleOpacity: 1,
                  bubbleScale: 1.035, mainSparkleScale: 1.04),
            .init(topSparkleOpacity: 1, mainSparkleOpacity: 1, sideSparkleOpacity: 1,
                  bubbleScale: 1.015, topSparkleScale: 1.04, sideSparkleScale: 1.04),
            .init(topSparkleOpacity: 0.78, mainSparkleOpacity: 0.82, sideSparkleOpacity: 0.72,
                  bubbleScale: 1, topSparkleScale: 0.96, mainSparkleScale: 0.96, sideSparkleScale: 0.96),
            .init(topSparkleOpacity: 0.36, mainSparkleOpacity: 0.4, sideSparkleOpacity: 0.32,
                  topSparkleScale: 0.88, mainSparkleScale: 0.88, sideSparkleScale: 0.88)
        ]
        let frames = stages.compactMap { renderedVoiceMark(stage: $0) }
        guard frames.count == stages.count else { return nil }
        return UIImage.animatedImage(with: frames, duration: 1.65)
    }

    private func renderedVoiceMark(stage: CarPlayVoiceMarkStage) -> UIImage? {
        let renderer = ImageRenderer(content: CarPlayVoiceMarkView(stage: stage))
        renderer.scale = 2
        renderer.isOpaque = false
        return renderer.uiImage
    }

    private func breathingSymbolImage(from symbol: UIImage?) -> UIImage? {
        guard let symbol, symbol.size.width > 0, symbol.size.height > 0 else { return symbol }

        let canvasSize = CGSize(width: 100, height: 100)
        let renderer = UIGraphicsImageRenderer(size: canvasSize)
        let scales: [CGFloat] = [0.92, 0.94, 0.96, 0.98, 1.00, 1.02, 1.04, 1.06, 1.08,
                                 1.06, 1.04, 1.02, 1.00, 0.98, 0.96, 0.94]
        let frames = scales.map { scale in
            renderer.image { context in
                context.cgContext.interpolationQuality = .high
                let largestDimension = 72 * scale
                let fitScale = min(
                    largestDimension / symbol.size.width,
                    largestDimension / symbol.size.height
                )
                let width = symbol.size.width * fitScale
                let height = symbol.size.height * fitScale
                let rect = CGRect(
                    x: (canvasSize.width - width) / 2,
                    y: (canvasSize.height - height) / 2,
                    width: width,
                    height: height
                )
                symbol.draw(in: rect)
            }
        }
        return UIImage.animatedImage(with: frames, duration: 1.6)
    }

    private func prepareAndStartQuiz() async {
        guard await requestVoicePermissions() else {
            guard currentQuiz != nil else { return }
            announcePermissionIssue()
            return
        }

        guard let quiz = currentQuiz else { return }
        let introduction = String(localized: "Let's begin \(quiz.title). I'll ask \(quiz.questions.count) questions. Say repeat to hear a question again, skip to pass a question, or stop to end the quiz.")
        speak(introduction) { [weak self] in
            self?.askCurrentQuestion()
        }
    }

    private func requestVoicePermissions() async -> Bool {
        let microphoneAllowed = await AVAudioApplication.requestRecordPermission()
        guard microphoneAllowed else { return false }

        let authorization = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
        return authorization == .authorized && speechRecognizer?.isAvailable == true
    }

    private func activateVoiceAudioSession() async throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(
            .playAndRecord,
            mode: .voiceChat,
            options: [.duckOthers, .allowBluetoothHFP]
        )

        if #available(iOS 27.0, *) {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                session.activate(options: []) { activated, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if activated {
                        continuation.resume(returning: ())
                    } else {
                        continuation.resume(throwing: CarPlayVoiceCaptureError.audioSessionActivationFailed)
                    }
                }
            }
        } else {
            try session.setActive(true)
        }
    }

    private func activatePlaybackAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    private func announcePermissionIssue() {
        speak(String(localized: "Voice access is off. Enable microphone and speech recognition in Settings when parked, then choose the quiz again.")) { [weak self] in
            self?.returnToHome()
        }
    }

    private func announceAudioIssue() {
        speak(String(localized: "I couldn't start the microphone. Check Shoquiz's microphone access and the CarPlay audio connection, then choose the quiz again when you're parked.")) { [weak self] in
            self?.returnToHome()
        }
    }

    private func askCurrentQuestion() {
        guard let quiz = currentQuiz else { return }
        guard quiz.questions.indices.contains(currentQuestionIndex) else {
            finishQuiz()
            return
        }

        let question = quiz.questions[currentQuestionIndex]
        let text = question.spokenPrompt(
            questionNumber: currentQuestionIndex + 1,
            totalQuestions: quiz.questions.count
        )
        speak(text) { [weak self] in
            self?.listenForAnswer()
        }
    }

    private func listenForAnswer() {
        guard currentQuiz?.questions.indices.contains(currentQuestionIndex) == true else { return }
        guard !isMuted else {
            transition(to: .muted)
            return
        }
        guard let speechRecognizer, speechRecognizer.isAvailable else {
            retryAfterRecognitionFailure()
            return
        }
        guard audioCaptureAttemptIdentifier == nil else { return }

        let sessionIdentifier = quizSessionIdentifier
        let attemptIdentifier = UUID()
        audioCaptureAttemptIdentifier = attemptIdentifier

        Task { @MainActor [weak self] in
            guard let self else { return }
            await self.startListeningForAnswer(
                using: speechRecognizer,
                sessionIdentifier: sessionIdentifier,
                attemptIdentifier: attemptIdentifier
            )
        }
    }

    private func startListeningForAnswer(
        using speechRecognizer: SFSpeechRecognizer,
        sessionIdentifier: UUID,
        attemptIdentifier: UUID
    ) async {
        do {
            try await activateVoiceAudioSession()
            let inputFormat = try await waitForInputFormat()
            guard isCurrentAudioCaptureAttempt(
                attemptIdentifier,
                sessionIdentifier: sessionIdentifier
            ) else { return }

            currentAnswerSegmentTranscript = ""
            completedAnswerSegments = []
            isFinalizingAnswer = false
            let request = SFSpeechAudioBufferRecognitionRequest()
            try startRecognitionSegment(
                using: speechRecognizer,
                request: request,
                inputFormat: inputFormat
            )

            guard isCurrentAudioCaptureAttempt(
                attemptIdentifier,
                sessionIdentifier: sessionIdentifier
            ) else {
                stopListening()
                return
            }

            audioCaptureAttemptIdentifier = nil
            transition(to: .listening)
            scheduleAnswerTimeout()
        } catch {
            guard isCurrentAudioCaptureAttempt(
                attemptIdentifier,
                sessionIdentifier: sessionIdentifier
            ) else { return }

            NSLog("Shoquiz CarPlay microphone startup failed: %@", String(describing: error))
            stopListening()
            announceAudioIssue()
        }
    }

    private func waitForInputFormat() async throws -> AVAudioFormat {
        for attempt in 0..<12 {
            try Task.checkCancellation()

            let format = audioEngine.inputNode.outputFormat(forBus: 0)
            if format.sampleRate > 0, format.channelCount > 0 {
                return format
            }

            if attempt < 11 {
                try await Task.sleep(for: .milliseconds(100))
            }
        }

        throw CarPlayVoiceCaptureError.invalidAudioFormat
    }

    private func isCurrentAudioCaptureAttempt(
        _ attemptIdentifier: UUID,
        sessionIdentifier: UUID
    ) -> Bool {
        audioCaptureAttemptIdentifier == attemptIdentifier
            && quizSessionIdentifier == sessionIdentifier
            && currentQuiz != nil
            && !isMuted
    }

    private func startRecognitionSegment(
        using speechRecognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest = SFSpeechAudioBufferRecognitionRequest(),
        inputFormat: AVAudioFormat? = nil
    ) throws {
        guard speechRecognizer.isAvailable else {
            throw CarPlayVoiceCaptureError.recognizerUnavailable
        }

        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        if let question = currentQuestion {
            request.contextualStrings = Array(Set(question.choices + question.correctAnswers))
        }
        if speechRecognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }

        let inputNode = audioEngine.inputNode
        let format = inputFormat ?? inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CarPlayVoiceCaptureError.invalidAudioFormat
        }

        if isInputTapInstalled {
            inputNode.removeTap(onBus: 0)
            isInputTapInstalled = false
        }
        inputNode.installTap(onBus: 0, bufferSize: 1_024, format: format) { buffer, _ in
            request.append(buffer)
        }
        isInputTapInstalled = true

        recognitionRequest = request
        let segmentIdentifier = UUID()
        activeRecognitionSegmentID = segmentIdentifier
        audioEngine.prepare()
        try audioEngine.start()

        recognitionTask = speechRecognizer.recognitionTask(with: request) { [weak self] result, error in
            let transcript = result?.bestTranscription.formattedString
            let didFinish = result?.isFinal == true
            let didFail = error != nil
            guard transcript != nil || didFinish || didFail else { return }

            Task { @MainActor [weak self] in
                self?.receiveRecognitionUpdate(
                    transcript: transcript,
                    didFinish: didFinish,
                    didFail: didFail,
                    segmentIdentifier: segmentIdentifier
                )
            }
        }
    }

    private func receiveRecognitionUpdate(
        transcript: String?,
        didFinish: Bool,
        didFail: Bool,
        segmentIdentifier: UUID
    ) {
        guard activeRecognitionSegmentID == segmentIdentifier else { return }

        if let transcript,
           !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            currentAnswerSegmentTranscript = transcript
        }

        if isFinalizingAnswer {
            if didFinish || didFail {
                commitCurrentAnswerSegment()
                finishAnswerCapture()
            }
            return
        }

        guard phase == .listening, didFinish || didFail else { return }
        commitCurrentAnswerSegment()
        restartRecognitionSegment(after: segmentIdentifier)
    }

    private func restartRecognitionSegment(after segmentIdentifier: UUID) {
        guard activeRecognitionSegmentID == segmentIdentifier,
              let speechRecognizer else { return }

        stopAudioInput()
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask = nil
        activeRecognitionSegmentID = nil

        do {
            try startRecognitionSegment(using: speechRecognizer)
        } catch {
            // Keep the five-second answer window open even if a later speech
            // segment cannot be restarted. Any earlier transcript is retained.
        }
    }

    private func scheduleAnswerTimeout() {
        answerTimeout?.cancel()
        answerTimeout = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(5))
            } catch {
                return
            }
            guard let self, !Task.isCancelled, self.phase == .listening else { return }
            self.finishListeningWindow()
        }
    }

    private func finishListeningWindow() {
        guard phase == .listening else { return }
        answerTimeout = nil
        transition(to: .thinking)
        isFinalizingAnswer = true
        stopAudioInput()
        recognitionRequest?.endAudio()

        guard activeRecognitionSegmentID != nil else {
            finishAnswerCapture()
            return
        }

        answerFinalizationTimeout?.cancel()
        answerFinalizationTimeout = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            guard let self, self.isFinalizingAnswer else { return }
            self.commitCurrentAnswerSegment()
            self.finishAnswerCapture()
        }
    }

    private func finishAnswerCapture() {
        guard isFinalizingAnswer else { return }
        let answer = (completedAnswerSegments + [currentAnswerSegmentTranscript])
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        stopListening()

        if answer.isEmpty {
            retryAfterRecognitionFailure()
        } else {
            handleAnswer(answer)
        }
    }

    private func commitCurrentAnswerSegment() {
        let transcript = currentAnswerSegmentTranscript
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !transcript.isEmpty {
            completedAnswerSegments.append(transcript)
        }
        currentAnswerSegmentTranscript = ""
    }

    private func stopAudioInput() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }

        guard isInputTapInstalled else { return }
        audioEngine.inputNode.removeTap(onBus: 0)
        isInputTapInstalled = false
    }

    private func stopListening() {
        audioCaptureAttemptIdentifier = nil
        answerTimeout?.cancel()
        answerTimeout = nil
        answerFinalizationTimeout?.cancel()
        answerFinalizationTimeout = nil
        isFinalizingAnswer = false
        activeRecognitionSegmentID = nil
        stopAudioInput()
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        currentAnswerSegmentTranscript = ""
        completedAnswerSegments = []
    }

    private func endCurrentQuiz() {
        guard currentQuiz != nil else { return }
        clearQuizSession()
    }

    private func toggleMute() {
        guard currentQuiz != nil else { return }

        isMuted.toggle()
        updateNavigationButtons()

        if isMuted, phase == .listening {
            stopListening()
            activatePlaybackAudioSession()
            transition(to: .muted)
        } else if !isMuted, phase == .muted {
            listenForAnswer()
        }
    }

    private func retryAfterRecognitionFailure() {
        transition(to: .thinking)
        speak(String(localized: "I didn't catch that. Please say your answer again.")) { [weak self] in
            self?.listenForAnswer()
        }
    }

    private func handleAnswer(_ answer: String) {
        let normalized = CarPlayQuizQuestion.normalize(answer)
        let commands = VoiceCommandVocabulary.current
        if commands.repeatPhrases.contains(normalized) {
            askCurrentQuestion()
            return
        }
        if commands.skipPhrases.contains(normalized) {
            let reference = currentQuestion?.referenceAnswer ?? ""
            let feedback = reference.isEmpty
                ? String(localized: "Skipped. Let's move on.")
                : String(localized: "Skipped. The answer is \(reference).")
            speak(feedback) { [weak self] in self?.advanceToNextQuestion() }
            return
        }
        if commands.stopPhrases.contains(normalized) {
            finishQuiz(wasStopped: true)
            return
        }

        guard let question = currentQuestion else { return }
        gradeAnswer(answer, for: question)
    }

    private func gradeAnswer(_ answer: String, for question: CarPlayQuizQuestion) {
        transition(to: .thinking)
        let sessionIdentifier = quizSessionIdentifier
        let questionIndex = currentQuestionIndex

        Task { [weak self] in
            guard let self else { return }
            let evaluation = await self.evaluateAnswer(answer, for: question)
            guard self.quizSessionIdentifier == sessionIdentifier,
                  self.currentQuestionIndex == questionIndex,
                  self.currentQuestion?.id == question.id else { return }

            if let evaluation {
                self.recordGradedAnswer(evaluation, for: question)
            } else if !question.correctAnswers.isEmpty {
                // If AI grading is unavailable, preserve a
                // deterministic fallback for questions with an answer key.
                self.recordGradedAnswer(question.matches(answer: answer), for: question)
            } else {
                // Open responses need semantic grading; never count them wrong
                // just because the selected model is unavailable.
                self.respondToUnscoredAnswer(for: question)
            }
        }
    }

    private func evaluateAnswer(_ answer: String, for question: CarPlayQuizQuestion) async -> Bool? {
        return await VoiceQuizAI.evaluate(
            question: question.prompt,
            acceptableAnswers: question.gradingAnswers,
            studentAnswer: answer,
            kind: question.gradingKind,
            choices: question.choices
        )
    }

    private func recordGradedAnswer(_ wasCorrect: Bool, for question: CarPlayQuizQuestion) {
        gradedQuestionCount += 1
        if wasCorrect {
            correctAnswerCount += 1
            speak(String(localized: "Correct.")) { [weak self] in
                self?.advanceToNextQuestion()
            }
            return
        }

        let reference = question.referenceAnswer
        let feedback = reference.isEmpty
            ? String(localized: "Not quite.")
            : String(localized: "Not quite. The answer is \(reference).")
        speak(feedback) { [weak self] in
            self?.advanceToNextQuestion()
        }
    }

    private func respondToUnscoredAnswer(for question: CarPlayQuizQuestion) {
        let feedback = question.referenceAnswer.isEmpty
            ? String(localized: "Thanks. I couldn't grade that answer with the selected AI model right now. Let's move on.")
            : String(localized: "Thanks. I couldn't grade that answer with the selected AI model right now. A reference answer is \(question.referenceAnswer). Let's move on.")
        speak(feedback) { [weak self] in
            self?.advanceToNextQuestion()
        }
    }

    private var currentQuestion: CarPlayQuizQuestion? {
        guard let quiz = currentQuiz,
              quiz.questions.indices.contains(currentQuestionIndex) else { return nil }
        return quiz.questions[currentQuestionIndex]
    }

    private func advanceToNextQuestion() {
        currentQuestionIndex += 1
        askCurrentQuestion()
    }

    private func finishQuiz(wasStopped: Bool = false) {
        guard let quiz = currentQuiz else {
            returnToHome()
            return
        }

        stopListening()
        let summary: String
        if gradedQuestionCount == 0 {
            summary = wasStopped
                ? String(localized: "Quiz stopped.")
                : String(localized: "Quiz complete. You answered all \(quiz.questions.count) questions.")
        } else if wasStopped {
            summary = String(localized: "Quiz stopped. You got \(correctAnswerCount) of \(gradedQuestionCount) scored questions correct.")
        } else {
            summary = String(localized: "Quiz complete. You got \(correctAnswerCount) of \(gradedQuestionCount) scored questions correct.")
        }

        speak(summary) { [weak self] in
            self?.returnToHome()
        }
    }

    private func speak(_ text: String, completion: @escaping () -> Void) {
        stopListening()
        if speechSynthesizer.isSpeaking {
            pendingSpeechCompletion = nil
            pendingSpeechIdentifier = nil
            speechSynthesizer.stopSpeaking(at: .immediate)
        }

        activatePlaybackAudioSession()
        pendingSpeechCompletion = completion

        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier)
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        pendingSpeechIdentifier = ObjectIdentifier(utterance)
        transition(to: .speaking)
        speechSynthesizer.speak(utterance)
    }

    private func finishCurrentUtterance(_ identifier: ObjectIdentifier) {
        guard pendingSpeechIdentifier == identifier else { return }
        pendingSpeechIdentifier = nil
        let completion = pendingSpeechCompletion
        pendingSpeechCompletion = nil
        completion?()
    }

    private func transition(to phase: CarPlayVoicePhase) {
        self.phase = phase
        CarPlayVoiceStatusCenter.shared.updatePhase(phase)
        voiceTemplate?.activateVoiceControlState(withIdentifier: phase.rawValue)
    }

    private func updateNavigationButtons() {
        endButton?.isEnabled = currentQuiz != nil
        muteButton?.isEnabled = currentQuiz != nil
        muteButton?.title = isMuted
            ? String(localized: "Unmute")
            : String(localized: "Mute")
    }

    private func returnToHome() {
        clearQuizSession()
        guard let voiceTemplate,
              interfaceController.topTemplate !== voiceTemplate else { return }
        interfaceController.popToRootTemplate(animated: true) { _, _ in }
    }

    private func clearQuizSession() {
        answerTimeout?.cancel()
        answerTimeout = nil
        quizSessionIdentifier = UUID()
        phase = .ready
        stopListening()
        pendingSpeechCompletion = nil
        pendingSpeechIdentifier = nil
        if speechSynthesizer.isSpeaking {
            speechSynthesizer.stopSpeaking(at: .immediate)
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        currentQuiz = nil
        currentQuestionIndex = 0
        correctAnswerCount = 0
        gradedQuestionCount = 0
        isMuted = false
        CarPlayVoiceStatusCenter.shared.finishSession()
        voiceTemplate?.activateVoiceControlState(withIdentifier: CarPlayVoicePhase.ready.rawValue)
        updateNavigationButtons()
    }
}

private enum CarPlayVoiceCaptureError: Error {
    case recognizerUnavailable
    case invalidAudioFormat
    case audioSessionActivationFailed
}

private struct CarPlayVoiceMarkStage {
    var topSparkleOpacity: CGFloat = 1
    var mainSparkleOpacity: CGFloat = 1
    var sideSparkleOpacity: CGFloat = 1
    var bubbleScale: CGFloat = 1
    var topSparkleScale: CGFloat = 1
    var mainSparkleScale: CGFloat = 1
    var sideSparkleScale: CGFloat = 1

    static let complete = CarPlayVoiceMarkStage()
}

@available(iOS 26.4, *)
private struct CarPlayVoiceMarkView: View {
    var stage: CarPlayVoiceMarkStage

    var body: some View {
        ZStack {
            glassBubble
                .scaleEffect(stage.bubbleScale)
                .offset(x: -7, y: 10)

            CarPlayGlassSparkle(
                opacity: stage.topSparkleOpacity,
                scale: stage.topSparkleScale,
                size: 16
            )
            .offset(x: -7, y: -31)

            CarPlayGlassSparkle(
                opacity: stage.mainSparkleOpacity,
                scale: stage.mainSparkleScale,
                size: 38
            )
            .offset(x: 29, y: -28)

            CarPlayGlassSparkle(
                opacity: stage.sideSparkleOpacity,
                scale: stage.sideSparkleScale,
                size: 19
            )
            .offset(x: 47, y: -2)
        }
        .frame(width: 132, height: 132)
        .accessibilityHidden(true)
    }

    // CarPlay voice states accept UIImage, so keep the SF Symbol transparent and
    // pre-render its glass tint, rim, and reflections into each frame.
    private var glassBubble: some View {
        ZStack {
            bubbleSymbol
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.78),
                            Color(red: 0.70, green: 0.86, blue: 1).opacity(0.55),
                            Color(red: 0.64, green: 0.78, blue: 1).opacity(0.38)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .opacity(0.58)

            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.clear)
                .glassEffect(
                    .clear.tint(Color(red: 0.70, green: 0.86, blue: 1).opacity(0.08)),
                    in: RoundedRectangle(cornerRadius: 24, style: .continuous)
                )
                .mask { bubbleSymbol }
                .opacity(0.08)

            bubbleSymbol
                .foregroundStyle(
                    LinearGradient(
                    colors: [
                        .white.opacity(0.10),
                        Color(red: 0.74, green: 0.87, blue: 1).opacity(0.04),
                        Color(red: 0.55, green: 0.70, blue: 0.96).opacity(0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            LinearGradient(
                colors: [
                    .white.opacity(0.14),
                    Color(red: 0.70, green: 0.84, blue: 1).opacity(0.055),
                    Color(red: 0.54, green: 0.68, blue: 0.94).opacity(0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .mask { bubbleSymbol }
            .opacity(0.54)

            bubbleSymbol
                .foregroundStyle(
                    LinearGradient(
                        colors: [
                            .white.opacity(0.15),
                            Color(red: 0.82, green: 0.92, blue: 1).opacity(0.06),
                            Color(red: 0.56, green: 0.72, blue: 0.96).opacity(0.12)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .scaleEffect(0.974)
                .opacity(0.50)

            LinearGradient(
                colors: [.white.opacity(0.74), .white.opacity(0.28), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(width: 76, height: 46)
            .rotationEffect(.degrees(-18))
            .offset(x: -13, y: -29)
            .blur(radius: 1.8)
            .mask { bubbleSymbol }
            .opacity(0.82)

            Capsule()
                .fill(
                    LinearGradient(
                        colors: [.white.opacity(0.94), .white.opacity(0.28), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 44, height: 3)
                .rotationEffect(.degrees(-17))
                .offset(x: -20, y: -29)
                .blur(radius: 0.8)
                .mask { bubbleSymbol }
                .opacity(0.90)
        }
        .frame(width: 112, height: 94)
        .shadow(color: Color(red: 0.52, green: 0.77, blue: 1).opacity(0.12), radius: 8, x: 0, y: 4)
    }

    private var bubbleSymbol: some View {
        Image(systemName: "bubble.left.fill")
            .resizable()
            .aspectRatio(contentMode: .fit)
    }
}

@available(iOS 26.4, *)
private struct CarPlayGlassSparkle: View {
    var opacity: CGFloat
    var scale: CGFloat
    var size: CGFloat

    var body: some View {
        ZStack {
            sparkleSymbol
                .foregroundStyle(
                    LinearGradient(
                        colors: [.white.opacity(0.86), .white.opacity(0.26), .white.opacity(0.58)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .opacity(0.72)

            Circle()
                .fill(.clear)
                .glassEffect(
                    .clear.tint(CarPlayVoiceMarkPalette.violet.opacity(0.08)),
                    in: Circle()
                )
                .mask { sparkleSymbol }
                .opacity(0.07)

            sparkleSymbol
                .foregroundStyle(CarPlayVoiceMarkPalette.sparkleGradient)
                .opacity(0.90)
                .scaleEffect(0.88)

            LinearGradient(
                colors: [.white.opacity(0.70), .white.opacity(0.20), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .mask { sparkleSymbol }
            .opacity(0.78)

            Ellipse()
                .fill(.white.opacity(0.52))
                .frame(width: size * 0.44, height: max(size * 0.10, 1))
                .rotationEffect(.degrees(-30))
                .offset(x: -size * 0.13, y: -size * 0.20)
                .blur(radius: max(size * 0.025, 0.4))
                .mask { sparkleSymbol }
        }
        .frame(width: size, height: size)
        .opacity(opacity)
        .scaleEffect(scale)
        .accessibilityHidden(true)
    }

    private var sparkleSymbol: some View {
        Image(systemName: "sparkle")
            .resizable()
            .aspectRatio(contentMode: .fit)
    }
}

private enum CarPlayVoiceMarkPalette {
    static let rose = Color(red: 220.0 / 255, green: 88.0 / 255, blue: 124.0 / 255)
    static let violet = Color(red: 167.0 / 255, green: 131.0 / 255, blue: 198.0 / 255)
    static let blue = Color(red: 83.0 / 255, green: 179.0 / 255, blue: 232.0 / 255)
    static let amber = Color(red: 238.0 / 255, green: 169.0 / 255, blue: 99.0 / 255)

    static let sparkleGradient = LinearGradient(
        stops: [
            .init(color: rose, location: 0.32),
            .init(color: violet, location: 0.45),
            .init(color: blue, location: 0.71),
            .init(color: amber, location: 0.88)
        ],
        // CSS -51° runs diagonally from the lower-right to the upper-left.
        startPoint: UnitPoint(x: 1.046, y: 0.942),
        endPoint: UnitPoint(x: -0.046, y: 0.058)
    )
}
#endif
