import SwiftUI
import AppKit
import ImageIO
import UniformTypeIdentifiers

// MARK: - Stage + palette (copied from CarPlayVoiceQuizCoordinator.swift)

struct CarPlayVoiceMarkStage {
    var topSparkleOpacity: CGFloat = 1
    var mainSparkleOpacity: CGFloat = 1
    var sideSparkleOpacity: CGFloat = 1
    var bubbleScale: CGFloat = 1
    var topSparkleScale: CGFloat = 1
    var mainSparkleScale: CGFloat = 1
    var sideSparkleScale: CGFloat = 1
}

enum CarPlayVoiceMarkPalette {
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
        startPoint: UnitPoint(x: 1.046, y: 0.942),
        endPoint: UnitPoint(x: -0.046, y: 0.058)
    )
}

let speakingStages: [CarPlayVoiceMarkStage] = [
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

// MARK: - Views (copied verbatim, availability changed to macOS 26)

@available(macOS 26.0, *)
struct CarPlayVoiceMarkView: View {
    var stage: CarPlayVoiceMarkStage

    var body: some View {
        ZStack {
            glassBubble
                .scaleEffect(stage.bubbleScale)
                .offset(x: -7, y: 10)

            CarPlayGlassSparkle(opacity: stage.topSparkleOpacity, scale: stage.topSparkleScale, size: 16)
                .offset(x: -7, y: -31)

            CarPlayGlassSparkle(opacity: stage.mainSparkleOpacity, scale: stage.mainSparkleScale, size: 38)
                .offset(x: 29, y: -28)

            CarPlayGlassSparkle(opacity: stage.sideSparkleOpacity, scale: stage.sideSparkleScale, size: 19)
                .offset(x: 47, y: -2)
        }
        .frame(width: 132, height: 132)
    }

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

@available(macOS 26.0, *)
struct CarPlayGlassSparkle: View {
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
    }

    private var sparkleSymbol: some View {
        Image(systemName: "sparkle")
            .resizable()
            .aspectRatio(contentMode: .fit)
    }
}

// MARK: - Rendering

let backdrop = Color(red: 0.17, green: 0.18, blue: 0.22)

@MainActor
func renderCGImage<V: View>(_ view: V, scale: CGFloat, opaque: Bool = false) -> CGImage? {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    renderer.isOpaque = opaque
    return renderer.cgImage
}

func savePNG(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try? rep.representation(using: .png, properties: [:])?.write(to: url)
}

func saveGIF(_ frames: [CGImage], delay: Double, to url: URL) {
    guard let dest = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.gif.identifier as CFString, frames.count, nil
    ) else { return }
    CGImageDestinationSetProperties(dest, [
        kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFLoopCount as String: 0]
    ] as CFDictionary)
    for frame in frames {
        CGImageDestinationAddImage(dest, frame, [
            kCGImagePropertyGIFDictionary as String: [kCGImagePropertyGIFDelayTime as String: delay]
        ] as CFDictionary)
    }
    CGImageDestinationFinalize(dest)
}

@available(macOS 26.0, *)
@MainActor
func run() {
    let outDir = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Desktop/CarPlayVoiceFrames", isDirectory: true)
    try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

    var gifFrames: [CGImage] = []

    for (index, stage) in speakingStages.enumerated() {
        let name = String(format: "frame_%02d", index)

        if let png = renderCGImage(CarPlayVoiceMarkView(stage: stage), scale: 4) {
            savePNG(png, to: outDir.appendingPathComponent("\(name).png"))
        }

        let onBackdrop = CarPlayVoiceMarkView(stage: stage)
            .padding(12)
            .background(backdrop)
        if let gif = renderCGImage(onBackdrop, scale: 2, opaque: true) {
            gifFrames.append(gif)
        }
    }

    let sheet = VStack(spacing: 12) {
        ForEach(0..<2, id: \.self) { row in
            HStack(spacing: 12) {
                ForEach(0..<6, id: \.self) { col in
                    let i = row * 6 + col
                    VStack(spacing: 4) {
                        if i < speakingStages.count {
                            CarPlayVoiceMarkView(stage: speakingStages[i])
                            Text("\(i)").font(.caption).foregroundStyle(.white.opacity(0.6))
                        } else {
                            Color.clear.frame(width: 132, height: 132)
                        }
                    }
                }
            }
        }
    }
    .padding(20)
    .background(backdrop)

    if let sheetImage = renderCGImage(sheet, scale: 2, opaque: true) {
        savePNG(sheetImage, to: outDir.appendingPathComponent("contact_sheet.png"))
    }

    saveGIF(gifFrames, delay: 1.65 / Double(speakingStages.count),
            to: outDir.appendingPathComponent("speaking.gif"))

    print("Wrote \(speakingStages.count) frames to \(outDir.path)")
    NSWorkspace.shared.open(outDir)
}

if #available(macOS 26.0, *) {
    _ = NSApplication.shared
    MainActor.assumeIsolated {
        run()
    }
} else {
    print("This script needs macOS 26 for glassEffect.")
    exit(1)
}