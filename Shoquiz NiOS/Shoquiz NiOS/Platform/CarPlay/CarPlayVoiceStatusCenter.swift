//
//  CarPlayVoiceStatusCenter.swift
//  CarPlayVoiceStatusCenter
//
//  Created by kat.
//
import Combine
import Foundation

@MainActor
final class CarPlayVoiceStatusCenter: ObservableObject {
    static let shared = CarPlayVoiceStatusCenter()

    @Published private(set) var isConnected = false
    @Published private(set) var isSessionActive = false
    @Published private(set) var quizTitle = ""
    @Published private(set) var phase: CarPlayVoicePhase = .ready

    func connect() {
        isConnected = true
    }

    func beginSession(title: String) {
        quizTitle = title
        isSessionActive = true
        updatePhase(.ready)
    }

    func updatePhase(_ phase: CarPlayVoicePhase) {
        self.phase = phase
    }

    func finishSession() {
        isSessionActive = false
        quizTitle = ""
        updatePhase(.ready)
    }

    func disconnect() {
        finishSession()
        isConnected = false
    }
}

enum CarPlayVoicePhase: String {
    case ready
    case speaking
    case listening
    case thinking
    case muted

    @available(iOS 16, *)
    var title: LocalizedStringResource {
        switch self {
        case .ready: "Load a quiz to begin"
        case .speaking: "Speaking"
        case .listening: "Listening"
        case .thinking: "Thinking"
        case .muted: "Microphone muted"
        }
    }

    var accessibilityDescription: String {
        if #available(iOS 16, *) {
            return String(localized: title)
        } else {
            return rawValue.capitalized
        }
    }
}
