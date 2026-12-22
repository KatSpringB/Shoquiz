//
//  misc.swift
//  misc
//
//  Created by kat on 10/11/26.
//

import SwiftUI
import Combine
import UIKit
import CoreText
import UniformTypeIdentifiers
import FoundationModels


struct FolderCardBackground: ViewModifier {
    let useGlass: Bool
    var isClassic: Bool = false
    private let shape = RoundedRectangle(cornerRadius: 16)

    @ViewBuilder
    func body(content: Content) -> some View {
        if isClassic {
            content.modifier(IOS4LibraryCardSurface(cornerRadius: 12))
        } else if useGlass {
            if #available(iOS 26, *) {
                content.glassEffect(.regular.interactive(), in: shape)
            } else {
                content.background(.thinMaterial, in: shape)
            }
        } else {
            content.background(.thinMaterial, in: shape)
        }
    }
}

struct IOS4LibraryCardSurface: ViewModifier {
    var cornerRadius: CGFloat = 12
    var showsShadow: Bool = true

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius)
    }

    func body(content: Content) -> some View {
        content
            .background {
                shape
                    .fill(
                        LinearGradient(
                            stops: [
                                .init(color: Color(red: 0.99, green: 0.995, blue: 1), location: 0),
                                .init(color: Color(red: 0.92, green: 0.94, blue: 0.96), location: 0.42),
                                .init(color: Color(red: 0.81, green: 0.84, blue: 0.88), location: 0.5),
                                .init(color: Color(red: 0.95, green: 0.96, blue: 0.98), location: 0.56),
                                .init(color: Color(red: 0.86, green: 0.88, blue: 0.91), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay {
                        shape.strokeBorder(
                            Color(red: 0.36, green: 0.41, blue: 0.47).opacity(0.78),
                            lineWidth: 0.75
                        )
                    }
                    .overlay {
                        shape.inset(by: 1).strokeBorder(
                            LinearGradient(
                                stops: [
                                    .init(color: .white.opacity(0.94), location: 0),
                                    .init(color: Color(white: 0.64).opacity(0.8), location: 0.5),
                                    .init(color: .white.opacity(0.72), location: 1)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.75
                        )
                    }
                    .overlay(alignment: .top) {
                        LinearGradient(
                            colors: [.white.opacity(0.5), .white.opacity(0.12), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 16)
                        .clipShape(RoundedRectangle(cornerRadius: max(0, cornerRadius - 1)))
                        .padding(1)
                    }
                    .shadow(
                        color: showsShadow ? .black.opacity(0.22) : .clear,
                        radius: showsShadow ? 2 : 0,
                        x: 0,
                        y: showsShadow ? 2 : 0
                    )
            }
    }
}

struct IOS4LibraryArtworkStyle: ViewModifier {
    var isEnabled: Bool
    var cornerRadius: CGFloat = 12

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: cornerRadius)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .overlay(alignment: .top) {
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.68), location: 0),
                            .init(color: .white.opacity(0.24), location: 0.58),
                            .init(color: .white.opacity(0.02), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 28)
                }
                .overlay(alignment: .bottom) {
                    LinearGradient(
                        colors: [.clear, .black.opacity(0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 9)
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [.white.opacity(0.76), .black.opacity(0.3)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(0.2), radius: 1, x: 0, y: 1)
        } else {
            content
        }
    }
}

struct IOS4LibraryCardButtonStyle: ButtonStyle {
    var isEnabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(isEnabled && configuration.isPressed ? 0.985 : 1)
            .offset(y: isEnabled && configuration.isPressed ? 1 : 0)
            .brightness(isEnabled && configuration.isPressed ? -0.035 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: configuration.isPressed)
    }
}
