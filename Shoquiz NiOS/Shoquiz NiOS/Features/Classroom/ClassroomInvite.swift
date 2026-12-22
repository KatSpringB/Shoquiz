//
//  ClassroomInvite.swift
//  ClassroomInvite
//
//  Created by kat on 9/30/26.
//


import Foundation
import MultipeerConnectivity
import UIKit
import Combine

struct ClassroomInvite: Identifiable {
    let id = UUID()
    var hostName: String
    var title: String
}

final class ClassroomClient: NSObject, ObservableObject {
    enum Phase { case idle, joining, lobby, question, reveal, finished }

    @Published var phase: Phase = .idle
    @Published var invite: ClassroomInvite?
    @Published var lobbyPlayers: [ClassroomPlayer] = []
    @Published var classTitle = ""
    @Published var question: ClassroomQuestionPublic?
    @Published var secondsLeft = 0
    @Published var hasAnswered = false
    @Published var wasCorrect: Bool?
    @Published var gained = 0
    @Published var myScore = 0
    @Published var correctAnswer = ""
    @Published var explanation = ""
    @Published var leaderboard: [ClassroomPlayer] = []
    @Published var quizFile: Data?
    @Published var saved = false
    @Published var errorText: String?

    var inClass: Bool { phase != .idle }
    private(set) var myName = ""

    private var myPeer: MCPeerID?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var session: MCSession?
    private var pendingHandler: ((Bool, MCSession?) -> Void)?
    private var timer: Timer?

    // MARK: always-on listening (call from ContentView)
    func startListening(name: String) {
        guard !name.isEmpty else { return }
        if advertiser != nil && name == myName { return }
        stopListening()
        myName = name
        let peer = MCPeerID(displayName: name)
        myPeer = peer
        let a = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: ClassroomQuiz.serviceType)
        a.delegate = self
        a.startAdvertisingPeer()
        advertiser = a
    }

    func stopListening() {
        advertiser?.stopAdvertisingPeer()
        advertiser = nil
        leave()
    }

    // MARK: invite handling
    func accept() {
        guard let h = pendingHandler, let peer = myPeer else { return }
        pendingHandler = nil
        invite = nil
        let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self
        session = s
        phase = .joining
        UIApplication.shared.isIdleTimerDisabled = true
        h(true, s)
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            if self?.phase == .joining { self?.leave() }
        }
    }

    func decline() {
        pendingHandler?(false, nil)
        pendingHandler = nil
        invite = nil
    }

    func leave() {
        timer?.invalidate()
        session?.disconnect()
        session = nil
        if let h = pendingHandler { h(false, nil); pendingHandler = nil }
        invite = nil
        phase = .idle
        question = nil
        hasAnswered = false
        wasCorrect = nil
        gained = 0
        myScore = 0
        leaderboard = []
        lobbyPlayers = []
        quizFile = nil
        saved = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: in-class actions
    func submit(_ text: String) {
        guard let q = question, phase == .question, !hasAnswered,
              let host = session?.connectedPeers.first else { return }
        hasAnswered = true
        if let data = try? JSONEncoder().encode(ClassroomAnswer(index: q.index, text: text)) {
            try? session?.send(data, toPeers: [host], with: .reliable)
        }
    }

    func saveQuiz() {
        guard let data = quizFile else { return }
        let docs = ShoquizViewModel.docs
        let safe = classTitle.replacingOccurrences(of: "/", with: "-")
        var url = docs.appendingPathComponent(safe).appendingPathExtension("shoquizn")
        var n = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = docs.appendingPathComponent("\(safe) \(n)").appendingPathExtension("shoquizn")
            n += 1
        }
        do { try data.write(to: url); saved = true }
        catch { errorText = "Couldn't save the quiz." }
    }

    private func handle(_ m: ClassroomMessage) {
        switch m {
        case .lobby(let players, let title):
            classTitle = title
            lobbyPlayers = players
            if phase == .joining { phase = .lobby }
        case .question(let q):
            question = q
            hasAnswered = false
            wasCorrect = nil
            gained = 0
            secondsLeft = q.seconds
            phase = .question
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
                guard let self = self else { t.invalidate(); return }
                if self.secondsLeft > 0 { self.secondsLeft -= 1 } else { t.invalidate() }
            }
        case .reveal(let c, let e):
            timer?.invalidate()
            correctAnswer = c
            explanation = e
            phase = .reveal
        case .result(let c, let g, let t):
            wasCorrect = c
            gained = g
            myScore = t
        case .leaderboard(let l):
            leaderboard = l
        case .finished(let l, let title, let file):
            timer?.invalidate()
            leaderboard = l
            classTitle = title
            quizFile = file
            phase = .finished
        }
    }
}

extension ClassroomClient: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser,
                    didReceiveInvitationFromPeer peerID: MCPeerID,
                    withContext context: Data?,
                    invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        DispatchQueue.main.async {
            // already in a class or already looking at an invite
            guard self.phase == .idle, self.pendingHandler == nil else {
                invitationHandler(false, nil)
                return
            }
            let title = context.flatMap { String(data: $0, encoding: .utf8) } ?? "a class"
            self.pendingHandler = invitationHandler
            self.invite = ClassroomInvite(hostName: peerID.displayName, title: title)
        }
    }
}

extension ClassroomClient: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        DispatchQueue.main.async {
            switch state {
            case .connected:
                if self.phase == .joining { self.phase = .lobby }
            case .notConnected:
                switch self.phase {
                case .joining, .lobby, .question, .reveal: self.leave()
                default: break      // finished: stay on results even after the teacher exits
                }
            default: break
            }
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        guard let m = try? JSONDecoder().decode(ClassroomMessage.self, from: data) else { return }
        DispatchQueue.main.async { self.handle(m) }
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {}
}
