//
//  IncomingShareRequest.swift
//  IncomingShareRequest
//
//  Created by kat on 9/29/26.
//


import SwiftUI
import Foundation
import Combine
import MultipeerConnectivity

extension Notification.Name {
    static let shoquizFilesChanged = Notification.Name("shoquizFilesChanged")
}

struct IncomingShareRequest: Identifiable {
    let id = UUID()
    let senderName: String
    let fileName: String
    let handler: (Bool) -> Void
}

final class QuizShareService: NSObject, ObservableObject {

    static let shared = QuizShareService()
    static let serviceType = "shoquiz-share"
    static let allowedExtensions: Set<String> = [
        "shoquiz", "shoquizn", "shoquizstudent", "shoquizstudentn", "shobun", "apkg"
    ]
    static let maxBytes: Int64 = 50 * 1024 * 1024

    @Published var nearbyPeers: [MCPeerID] = []
    @Published var incoming: IncomingShareRequest?
    @Published var statusMessage: String?

    private var myPeerID: MCPeerID?
    private var session: MCSession?
    private var advertiser: MCNearbyServiceAdvertiser?
    private var browser: MCNearbyServiceBrowser?
    private var runningName: String?

    private var pendingFile: URL?
    private var pendingPeer: MCPeerID?
    private var acceptedPeer: MCPeerID?
    private var timeoutWork: DispatchWorkItem?
    private var restartWork: DispatchWorkItem?
    private var progressObservation: NSKeyValueObservation?

    var myName: String {
        (UserDefaults.standard.string(forKey: "shareDisplayName") ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isTeacherMode: Bool {
        UserDefaults.standard.string(forKey: "libraryMode") == "teacher"
    }

    // MARK: Always-on listening (everyone can receive)

    func startListening() {
        let name = myName
        guard !name.isEmpty else { stopListening(); return }
        if runningName == name, advertiser != nil { return }

        stopListening()

        let peer = MCPeerID(displayName: name)
        let s = MCSession(peer: peer, securityIdentity: nil, encryptionPreference: .required)
        s.delegate = self

        let adv = MCNearbyServiceAdvertiser(peer: peer, discoveryInfo: nil, serviceType: Self.serviceType)
        adv.delegate = self
        adv.startAdvertisingPeer()

        myPeerID = peer
        session = s
        advertiser = adv
        runningName = name
    }

    func stopListening() {
        progressObservation = nil
        pillEnd()
        advertiser?.stopAdvertisingPeer()
        browser?.stopBrowsingForPeers()
        session?.disconnect()
        advertiser = nil
        browser = nil
        session = nil
        myPeerID = nil
        runningName = nil
        pendingFile = nil
        pendingPeer = nil
        acceptedPeer = nil
        DispatchQueue.main.async { self.nearbyPeers = [] }
    }

    // Called when the name changes, so typing doesn't restart it on every keystroke
    func restartSoon() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.startListening() }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0, execute: work)
    }

    // MARK: Browsing (only while the Send sheet is open)

    func startBrowsing() {
        startListening()
        guard let peer = myPeerID, browser == nil else { return }
        let b = MCNearbyServiceBrowser(peer: peer, serviceType: Self.serviceType)
        b.delegate = self
        b.startBrowsingForPeers()
        browser = b
    }

    func stopBrowsing() {
        guard pendingPeer == nil else { return }   // keep alive while an invite is in flight
        browser?.stopBrowsingForPeers()
        browser = nil
        DispatchQueue.main.async { self.nearbyPeers = [] }
    }

    // MARK: Sending (Teacher mode only)

    func send(_ file: URL, to peer: MCPeerID) {
        guard isTeacherMode else { return }
        guard let session, let browser else { return }

        pendingFile = file
        pendingPeer = peer

        let context = try? JSONEncoder().encode([
            "sender": myName,
            "file": file.lastPathComponent
        ])
        browser.invitePeer(peer, to: session, withContext: context, timeout: 30)
        post("Waiting for \(peer.displayName) to accept…")
        pill("Waiting for \(peer.displayName)…", progress: nil)

        let work = DispatchWorkItem { [weak self] in
            guard let self, self.pendingPeer == peer else { return }
            self.post("\(peer.displayName) didn't accept.")
            self.finishSending()
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 35, execute: work)
    }

    private func finishSending() {
        progressObservation = nil
        pillEnd()
        timeoutWork?.cancel()
        pendingFile = nil
        pendingPeer = nil
        browser?.stopBrowsingForPeers()
        browser = nil
        DispatchQueue.main.async { self.nearbyPeers = [] }
    }
    private func pill(_ text: String, progress: Double?) {
        Task { @MainActor in
            ActivityStatusCenter.shared.updateSend(text, progress: progress)
        }
    }

    private func pillEnd() {
        Task { @MainActor in
            ActivityStatusCenter.shared.endSend()
        }
    }
    private func post(_ message: String) {
        DispatchQueue.main.async { self.statusMessage = message }
    }

    private static var documentsURL: URL {
        ShoquizViewModel.docs
    }
}

// MARK: - Advertiser (receiving side)

extension QuizShareService: MCNearbyServiceAdvertiserDelegate {
    func advertiser(
        _ advertiser: MCNearbyServiceAdvertiser,
        didReceiveInvitationFromPeer peerID: MCPeerID,
        withContext context: Data?,
        invitationHandler: @escaping (Bool, MCSession?) -> Void
    ) {
        let info = context.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        let sender = info["sender"] ?? peerID.displayName
        let file = info["file"] ?? "a quiz"

        DispatchQueue.main.async {
            // One request at a time
            guard self.incoming == nil else {
                invitationHandler(false, nil)
                return
            }
            self.incoming = IncomingShareRequest(senderName: sender, fileName: file) { accepted in
                if accepted { self.acceptedPeer = peerID }
                invitationHandler(accepted, accepted ? self.session : nil)
            }
        }
    }

    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        print("Shoquiz share advertise failed:", error)
    }
}

// MARK: - Browser (sending side)

extension QuizShareService: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String: String]?) {
        DispatchQueue.main.async {
            if !self.nearbyPeers.contains(peerID) { self.nearbyPeers.append(peerID) }
        }
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        DispatchQueue.main.async { self.nearbyPeers.removeAll { $0 == peerID } }
    }

    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        post("Couldn't search for devices. Check Local Network permission.")
    }
}

// MARK: - Session

extension QuizShareService: MCSessionDelegate {

    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        guard state == .connected, peerID == pendingPeer, let file = pendingFile else { return }
        timeoutWork?.cancel()
        post("Sending to \(peerID.displayName)…")
        
        let progress = session.sendResource(at: file, withName: file.lastPathComponent, toPeer: peerID) { [weak self] error in
            guard let self else { return }
            if let error {
                self.post("Send failed: \(error.localizedDescription)")
            } else {
                self.post("Sent to \(peerID.displayName).")
            }
            self.finishSending()
        }
        
        pill("Sending to \(peerID.displayName)…", progress: 0)
        progressObservation = progress?.observe(\.fractionCompleted) { [weak self] p, _ in
            self?.pill("Sending to \(peerID.displayName)…", progress: p.fractionCompleted)
        }
    }

    func session(
        _ session: MCSession,
        didFinishReceivingResourceWithName resourceName: String,
        fromPeer peerID: MCPeerID,
        at localURL: URL?,
        withError error: Error?
    ) {
        // Only accept files from the person who was just approved
        guard peerID == acceptedPeer else { return }
        acceptedPeer = nil
        guard error == nil, let localURL else { return }

        let name = (resourceName as NSString).lastPathComponent
        let ext = (name as NSString).pathExtension.lowercased()
        let size = (try? FileManager.default.attributesOfItem(atPath: localURL.path)[.size] as? Int64) ?? 0

        guard Self.allowedExtensions.contains(ext), size <= Self.maxBytes else {
            try? FileManager.default.removeItem(at: localURL)
            return
        }

        var dest = Self.documentsURL.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            let base = dest.deletingPathExtension().lastPathComponent
            dest = Self.documentsURL.appendingPathComponent(
                "\(base)-\(Int(Date().timeIntervalSince1970)).\(ext)"
            )
        }

        do {
            try FileManager.default.moveItem(at: localURL, to: dest)
            post("Received \(dest.deletingPathExtension().lastPathComponent) from \(peerID.displayName).")
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .shoquizFilesChanged, object: nil)
            }
        } catch {
            post("Couldn't save the received quiz.")
        }
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {}
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {}
}

// MARK: - Send sheet

struct SendQuizSheet: View {
    let file: URL
    @ObservedObject private var share = QuizShareService.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                if share.myName.isEmpty {
                    Text("Set your name in Settings before sending.")
                        .foregroundStyle(.secondary)
                } else if share.nearbyPeers.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Looking for nearby devices…")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(share.nearbyPeers, id: \.self) { peer in
                        Button {
                            share.send(file, to: peer)
                            dismiss()
                        } label: {
                            Label(peer.displayName, systemImage: "person.fill")
                        }
                    }
                }
            }
            .navigationTitle("Send Quiz")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { share.startBrowsing() }
        .onDisappear { share.stopBrowsing() }
    }
}

// MARK: - Root modifier (listener, accept alert, status, send sheet)

struct QuizShareModifier: ViewModifier {
    @ObservedObject var vm: ShoquizViewModel
    @Binding var sendFile: URL?

    @ObservedObject private var share = QuizShareService.shared
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("shareDisplayName") private var shareName: String = ""

    func body(content: Content) -> some View {
        content
            .onAppear { share.startListening() }
            .onChange(of: scenePhase) { phase in
                if phase == .active {
                    share.startListening()
                } else if phase == .background {
                    share.stopListening()
                }
            }
            .onChange(of: shareName) { _ in share.restartSoon() }
            // Never interrupt a quiz in progress
            .onChange(of: share.incoming?.id) { _ in
                if vm.quizActive, let request = share.incoming {
                    request.handler(false)
                    share.incoming = nil
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .shoquizFilesChanged)) { _ in
                vm.loadFiles()
            }
            .alert(
                "Incoming Quiz",
                isPresented: Binding(get: { share.incoming != nil }, set: { _ in }),
                presenting: share.incoming
            ) { request in
                Button("Accept") {
                    request.handler(true)
                    share.incoming = nil
                }
                Button("Decline", role: .cancel) {
                    request.handler(false)
                    share.incoming = nil
                }
            } message: { request in
                Text("\(request.senderName) wants to send you “\(request.fileName)”.")
            }
            .alert(
                "Quiz Sharing",
                isPresented: Binding(
                    get: { share.statusMessage != nil },
                    set: { if !$0 { share.statusMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(share.statusMessage ?? "")
            }
            .sheet(item: Binding(
                get: { sendFile.map { IdentifiableURL(url: $0) } },
                set: { sendFile = $0?.url }
            )) { wrapped in
                SendQuizSheet(file: wrapped.url)
            }
    }
}
