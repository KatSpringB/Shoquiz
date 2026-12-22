//
//  ClassroomHost.swift
//  ClassroomHost
//
//  Created by kat on 9/30/26.
//


import Foundation
import MultipeerConnectivity
import UIKit
import Combine

final class ClassroomHost: NSObject, ObservableObject {
    enum Phase { case lobby, question, reveal, finished }

    @Published var phase: Phase = .lobby
    @Published var players: [ClassroomPlayer] = []
    @Published var nearby: [String] = []          // students found on the network
    @Published var invited: Set<String> = []
    @Published var currentIndex = 0
    @Published var secondsLeft = 0
    @Published var answeredCount = 0
    @Published var allowStudentSave = true
    @Published var secondsPerQuestion = 20

    let quiz: LoadedQuiz

    private let myPeer: MCPeerID
    private let browser: MCNearbyServiceBrowser
    private var found: [String: MCPeerID] = [:]
    private var sessions: [MCSession] = []
    private var peers: [String: (peer: MCPeerID, session: MCSession)] = [:]
    private var answers: [String: (text: String, left: Int)] = [:]
    private var timer: Timer?

    var current: ClassroomQuestion { quiz.questions[currentIndex] }
    var ranked: [ClassroomPlayer] { players.sorted { $0.score > $1.score } }

    init(quiz: LoadedQuiz, hostName: String) {
        self.quiz = quiz
        myPeer = MCPeerID(displayName: hostName.isEmpty ? "Teacher" : hostName)
        browser = MCNearbyServiceBrowser(peer: myPeer, serviceType: ClassroomQuiz.serviceType)
        super.init()
        browser.delegate = self
    }

    // MARK: lifecycle
    func openLobby() {
        browser.startBrowsingForPeers()
        UIApplication.shared.isIdleTimerDisabled = true
    }

    func close() {
        timer?.invalidate()
        browser.stopBrowsingForPeers()
        sessions.forEach { $0.disconnect() }
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: invites
    func invite(_ name: String) {
        guard phase == .lobby, let peer = found[name],
              !players.contains(where: { $0.name == name }) else { return }
        let s = sessionWithRoom()
        peers[name] = (peer, s)
        invited.insert(name)
        browser.invitePeer(peer, to: s, withContext: quiz.title.data(using: .utf8), timeout: 30)
    }

    func inviteAll() { nearby.forEach { invite($0) } }

    // MARK: flow
    func start() {
        guard !players.isEmpty, !quiz.questions.isEmpty else { return }
        browser.stopBrowsingForPeers()            // no late joins
        showQuestion(0)
    }

    func next() {
        if currentIndex + 1 < quiz.questions.count { showQuestion(currentIndex + 1) } else { finish() }
    }

    private func showQuestion(_ i: Int) {
        currentIndex = i
        answers = [:]
        answeredCount = 0
        secondsLeft = secondsPerQuestion
        phase = .question
        let q = quiz.questions[i]
        broadcast(.question(ClassroomQuestionPublic(index: i, total: quiz.questions.count,
                                                    prompt: q.prompt, type: q.type,
                                                    choices: q.choices, seconds: secondsPerQuestion)))
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.secondsLeft -= 1
            if self.secondsLeft <= 0 { self.reveal() }
        }
    }

    func reveal() {
        guard phase == .question else { return }
        timer?.invalidate()
        let q = current
        for i in players.indices {
            let name = players[i].name
            var gained = 0
            var correct = false
            if q.isGraded, let a = answers[name], matches(a.text, q.answer) {
                correct = true
                gained = 500 + 500 * a.left / max(secondsPerQuestion, 1)
                players[i].score += gained
            }
            send(.result(correct: correct, gained: gained, total: players[i].score), to: name)
        }
        phase = .reveal
        broadcast(.reveal(correct: q.answer, explanation: q.explanation))
        broadcast(.leaderboard(ranked))
    }

    private func finish() {
        phase = .finished
        broadcast(.finished(leaderboard: ranked, title: quiz.title,
                            quizFile: allowStudentSave ? quiz.raw : nil))
    }

    private func handleAnswer(_ a: ClassroomAnswer, from name: String) {
        guard phase == .question, a.index == currentIndex, answers[name] == nil else { return }
        answers[name] = (a.text, secondsLeft)
        answeredCount = answers.count
        if answers.count >= players.count { reveal() }
    }

    private func matches(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        return norm(a) == norm(b)
    }

    // MARK: results export
    func resultsCSV() -> URL? {
        var lines = ["Rank,Name,Score"]
        for (i, p) in ranked.enumerated() {
            lines.append("\(i + 1),\"\(p.name.replacingOccurrences(of: "\"", with: "\"\""))\",\(p.score)")
        }
        let safe = quiz.title.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe) results.csv")
        do { try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8); return url }
        catch { return nil }
    }

    // MARK: networking helpers (MC caps a session at 8 devices, so 7 students per session)
    private func sessionWithRoom() -> MCSession {
        if let s = sessions.first(where: { s in peers.values.filter { $0.session === s }.count < 7 }) { return s }
        let s = MCSession(peer: myPeer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        sessions.append(s)
        return s
    }

    private func broadcast(_ m: ClassroomMessage) {
        guard let data = try? JSONEncoder().encode(m) else { return }
        for s in sessions where !s.connectedPeers.isEmpty {
            try? s.send(data, toPeers: s.connectedPeers, with: .reliable)
        }
    }

    private func send(_ m: ClassroomMessage, to name: String) {
        guard let entry = peers[name], let data = try? JSONEncoder().encode(m) else { return }
        try? entry.session.send(data, toPeers: [entry.peer], with: .reliable)
    }

    private func sendLobby() { broadcast(.lobby(players: players, title: quiz.title)) }
}

extension ClassroomHost: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            let name = peerID.displayName
            guard name != self.myPeer.displayName else { return }
            self.found[name] = peerID
            if !self.nearby.contains(name) { self.nearby.append(name) }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            let name = peerID.displayName
            guard self.found[name] == peerID else { return }
            self.found[name] = nil
            if !self.players.contains(where: { $0.name == name }) {
                self.nearby.removeAll { $0 == name }
                self.invited.remove(name)
            }
        }
    }
}

extension ClassroomHost: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            let name = peerID.displayName
            switch state {
            case .connected:
                if !self.players.contains(where: { $0.name == name }) {
                    self.players.append(ClassroomPlayer(name: name))
                }
                self.sendLobby()
            case .notConnected:
                if self.phase == .lobby, self.peers[name]?.peer == peerID {
                    self.players.removeAll { $0.name == name }
                    self.peers[name] = nil
                    self.invited.remove(name)       // declined or dropped, so they can be invited again
                    self.sendLobby()
                }
            default: break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let a = try? JSONDecoder().decode(ClassroomAnswer.self, from: data) else { return }
        DispatchQueue.main.async { self.handleAnswer(a, from: peerID.displayName) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
