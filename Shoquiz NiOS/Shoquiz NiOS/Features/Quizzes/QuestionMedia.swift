//
//  QuestionMedia.swift
//  QuestionMedia
//
//  Created by kat on 10/18/26.
//


import SwiftUI
import AVFoundation
import AVKit
import UniformTypeIdentifiers
import Combine

// MARK: - Model (stored inside the quiz file as base64)

struct QuestionMedia: Codable, Equatable {
    var kind: String   // "audio" or "video"
    var ext: String    // "mp3", "m4a", "mp4", "mov"...
    var data: String   // base64

    static let maxBytes = 10 * 1024 * 1024   // 10 MB cap per clip

    var isVideo: Bool { kind == "video" }
    var byteCount: Int { data.count * 3 / 4 }

    static func kind(forExtension ext: String) -> String? {
        guard let type = UTType(filenameExtension: ext) else { return nil }
        if type.conforms(to: .audio) { return "audio" }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return "video" }
        return nil
    }

    /// Decodes the base64 into a temp file AVFoundation can play (cached per run).
    func writeToTemp() -> URL? {
        let tag = "\(data.prefix(64))\(data.suffix(64))".hashValue
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("shoquiz-media-\(data.count)-\(tag).\(ext)")
        if FileManager.default.fileExists(atPath: url.path) { return url }
        guard let raw = Data(base64Encoded: data, options: .ignoreUnknownCharacters) else { return nil }
        do {
            try raw.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}

private func activatePlaybackSession() {
    try? AVAudioSession.sharedInstance().setCategory(.playback)
    try? AVAudioSession.sharedInstance().setActive(true)
}

// MARK: - Player view (used in the quiz, study and the maker)

struct QuestionMediaView: View {
    let media: QuestionMedia

    @State private var fileURL: URL?
    @State private var failed = false

    var body: some View {
        Group {
            if let fileURL {
                if media.isVideo {
                    VideoClip(url: fileURL)
                } else {
                    AudioClip(url: fileURL)
                }
            } else if failed {
                Label("Couldn't load media", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .onAppear { load() }
    }

    private func load() {
        guard fileURL == nil else { return }
        let m = media
        DispatchQueue.global(qos: .userInitiated).async {
            let url = m.writeToTemp()
            DispatchQueue.main.async {
                if let url { fileURL = url } else { failed = true }
            }
        }
    }
}

private struct VideoClip: View {
    let url: URL
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .frame(height: 220)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .onAppear {
                activatePlaybackSession()
                player = AVPlayer(url: url)
            }
            .onDisappear {
                player?.pause()
                player = nil
            }
    }
}

private final class AudioController: ObservableObject {
    @Published var isPlaying = false
    private var player: AVPlayer?
    private var endObserver: NSObjectProtocol?

    func load(_ url: URL) {
        activatePlaybackSession()
        let item = AVPlayerItem(url: url)
        player = AVPlayer(playerItem: item)
        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.player?.seek(to: .zero)
            self?.isPlaying = false
        }
    }

    func toggle() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    func stop() {
        player?.pause()
        isPlaying = false
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player = nil
    }
}

private struct AudioClip: View {
    let url: URL
    @StateObject private var audio = AudioController()

    var body: some View {
        Button {
            audio.toggle()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: audio.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 40))
                Text(audio.isPlaying ? "Playing…" : "Play audio")
                    .font(.headline)
                Spacer()
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .onAppear { audio.load(url) }
        .onDisappear { audio.stop() }
    }
}
