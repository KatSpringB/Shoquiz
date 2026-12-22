//
//  LibraryBackgroundPreset.swift
//  LibraryBackgroundPreset
//
//  Created by kat on 9/28/26.
//


import SwiftUI
import UIKit
import PhotosUI

// MARK: - Library Background

enum LibraryBackgroundPreset: String, CaseIterable, Identifiable {
    case none, sunset, ocean, forest, grape, midnight, stripes, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .sunset: return "Sunset"
        case .ocean: return "Ocean"
        case .forest: return "Forest"
        case .grape: return "Grape"
        case .midnight: return "Midnight"
        case .stripes: return "Stripes"
        case .custom: return "Photo"
        }
    }

    var colors: [Color] {
        switch self {
        case .sunset:   return [.orange, .pink]
        case .ocean:    return [.cyan, .blue]
        case .forest:   return [.green, .mint]
        case .grape:    return [.purple, .indigo]
        case .midnight: return [Color(red: 0.05, green: 0.05, blue: 0.2), .black]
        case .stripes:  return []
        default:        return []
        }
    }
}

enum LibraryBackgroundStore {
    static var imageURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory,
                                           in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("LibraryBackground.jpg")
    }

    static func save(_ image: UIImage) {
        // Downscale so a huge photo doesn't eat memory
        let maxSide: CGFloat = 1600
        let scale = min(1, maxSide / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let resized = UIGraphicsImageRenderer(size: size).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        if let data = resized.jpegData(compressionQuality: 0.85) {
            try? data.write(to: imageURL)
        }
    }

    static func load() -> UIImage? {
        UIImage(contentsOfFile: imageURL.path)
    }
}

struct LibraryBackgroundView: View {
    @AppStorage("libraryBackground") private var raw: String = LibraryBackgroundPreset.none.rawValue
    @AppStorage("libraryBackgroundRev") private var rev: Int = 0

    var body: some View {
        let preset = LibraryBackgroundPreset(rawValue: raw) ?? .none
        Group {
            switch preset {
            case .none:
                Color.clear
            case .stripes:
                GeometryReader { geo in
                    Image("IOS4Stripes")
                        .resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            case .custom:
                if let image = LibraryBackgroundStore.load() {
                    GeometryReader { geo in
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .overlay(Color.black.opacity(0.15))
                    }
                    .id(rev)
                } else {
                    Color.clear
                }
            default:
                LinearGradient(colors: preset.colors,
                               startPoint: .topLeading,
                               endPoint: .bottomTrailing)
                    .opacity(0.85)
            }
        }
    }
}

struct HideListBackgroundModifier: ViewModifier {
    let hide: Bool
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *), hide {
            content.scrollContentBackground(.hidden)
        } else {
            content
        }
    }
}

@available(iOS 16.0, *)
struct LibraryBackgroundPhotoButton: View {
    @AppStorage("libraryBackground") private var raw: String = LibraryBackgroundPreset.none.rawValue
    @AppStorage("libraryBackgroundRev") private var rev: Int = 0
    @State private var item: PhotosPickerItem?

    var body: some View {
        PhotosPicker(selection: $item, matching: .images) {
            Label("Choose Photo…", systemImage: "photo")
        }
        .onChange(of: item) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    LibraryBackgroundStore.save(image)
                    rev += 1
                    raw = LibraryBackgroundPreset.custom.rawValue
                }
                item = nil
            }
        }
    }
}

// MARK: - App Icons

struct AppIconChoice: Identifiable {
    let id: String
    let title: String
    /// nil = primary icon. Otherwise the asset catalog icon set name.
    let alternateName: String?
    /// Name of a regular image set used only to preview it in Settings.
    let previewImage: String

    static let selectedIDStorageKey = "selectedAppIconID"
    static let classicInterfaceID = "skeo"

    static func id(forAlternateName name: String?) -> String {
        all.first(where: { $0.alternateName == name })?.id ?? "default"
    }

    static let all: [AppIconChoice] = [
        .init(id: "default", title: "iOS 26", alternateName: nil,         previewImage: "IconPreview-Default"),
        .init(id: "flat",  title: "iOS 11",  alternateName: "AppIconFlat", previewImage: "flatty"),
        .init(id: "sevenflat",  title: "iOS 7",  alternateName: "AppIcon7", previewImage: "savant"),
        .init(id: "skeo",  title: "iOS 4",  alternateName: "AppIcon6", previewImage: "sixy"),
        .init(id: "pink",  title: "Pink",  alternateName: "AppIconPink", previewImage: "IconPreview-Pink"),
        .init(id: "classic",    title: "Classic",    alternateName: "AppIconClassic",  previewImage: "Classy"),
        .init(id: "lite",  title: "Shoquiz Lite",  alternateName: "sholite", previewImage: "lite"),
        .init(id: "s",    title: "The S",    alternateName: "AppIconS",  previewImage: "essy"),
        .init(id: "tslq",  title: "The S Remastered",    alternateName: "tslq",  previewImage: "IconPreview-tslq")
       
    ]
}

// MARK: - Free promo (ends after Dec 22, 2026)

enum FreePromo {
    /// Start of Dec 23, 2026 local time, so Dec 22 is the last free day.
    /// If the date ever fails to build, the promo is off rather than free forever.
    static let end: Date = {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 23
        return Calendar.current.date(from: c) ?? .distantPast
    }()

    static var isActive: Bool { Date() < end }

    static let freeIconIDs: Set<String> = ["default", "skeo"]   // iOS 26, iOS 4
    static let freeBackgrounds: Set<LibraryBackgroundPreset> = [.none, .stripes]
}
