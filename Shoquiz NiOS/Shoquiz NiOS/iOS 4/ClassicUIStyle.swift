//
//  ClassicUIStyle.swift
//  ClassicUIStyle
//
//  Created by kat.
//
import SwiftUI

struct ClassicTabItem: Identifiable {
    let id: Int
    let title: LocalizedStringKey
    let systemImage: String
}

extension EnvironmentValues {
    @Entry var classicUIEnabled = false
}

enum ClassicButtonTone {
    case primary
    case success
    case secondary
    case warning

    fileprivate var palette: ClassicButtonPalette {
        switch self {
        case .primary:
            ClassicButtonPalette(
                top: Color(red: 0.33, green: 0.46, blue: 0.62),
                middle: Color(red: 0.24, green: 0.39, blue: 0.58),
                bottom: Color(red: 0.18, green: 0.29, blue: 0.46),
                border: Color(red: 0.11, green: 0.19, blue: 0.31)
            )
        case .success:
            ClassicButtonPalette(
                top: Color(red: 0.43, green: 0.68, blue: 0.50),
                middle: Color(red: 0.29, green: 0.52, blue: 0.37),
                bottom: Color(red: 0.20, green: 0.39, blue: 0.27),
                border: Color(red: 0.10, green: 0.26, blue: 0.16)
            )
        case .secondary:
            ClassicButtonPalette(
                top: Color(red: 0.72, green: 0.76, blue: 0.80),
                middle: Color(red: 0.52, green: 0.57, blue: 0.62),
                bottom: Color(red: 0.39, green: 0.44, blue: 0.50),
                border: Color(red: 0.23, green: 0.27, blue: 0.32)
            )
        case .warning:
            ClassicButtonPalette(
                top: Color(red: 0.88, green: 0.68, blue: 0.34),
                middle: Color(red: 0.67, green: 0.47, blue: 0.18),
                bottom: Color(red: 0.50, green: 0.35, blue: 0.12),
                border: Color(red: 0.32, green: 0.22, blue: 0.07)
            )
        }
    }
}

private struct ClassicButtonPalette {
    var top: Color
    var middle: Color
    var bottom: Color
    var border: Color
}

private struct ClassicButtonStyle: ButtonStyle {
    var tone: ClassicButtonTone = .primary
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        var resolvedTone = tone
        if configuration.role == .cancel {
            resolvedTone = .secondary
        } else if configuration.role == .destructive {
            resolvedTone = .warning
        }
        let palette = resolvedTone.palette
        let gradientStops: [Gradient.Stop] = isEnabled
            ? [
                .init(color: palette.top, location: 0),
                .init(color: palette.middle, location: 0.48),
                .init(color: palette.bottom, location: 0.49),
                .init(color: palette.bottom, location: 1)
            ]
            : [
                .init(color: .clear, location: 0),
                .init(color: .clear, location: 1)
            ]

        return configuration.label
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .font(
                .custom(
                    "Helvetica Neue",
                    size: compact ? 14 : 17,
                    relativeTo: compact ? .subheadline : .body
                )
                .weight(.bold)
            )
            .foregroundStyle(isEnabled ? Color.white : Color.primary)
            .shadow(
                color: isEnabled ? Color.black.opacity(0.48) : .clear,
                radius: 0,
                x: 0,
                y: -1
            )
            .padding(.horizontal, isEnabled ? (compact ? 5 : 10) : 0)
            .frame(minWidth: isEnabled ? 44 : 0, minHeight: isEnabled ? 44 : 0)
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(
                        LinearGradient(
                            stops: gradientStops,
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isEnabled ? palette.border : .clear, lineWidth: isEnabled ? 1 : 0)
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.white.opacity(isEnabled ? 0.58 : 0))
                    .frame(height: 1)
                    .padding(.horizontal, 10)
                    .padding(.top, 1)
            }
            .shadow(
                color: isEnabled ? Color.white.opacity(0.48) : .clear,
                radius: 0,
                x: 0,
                y: 1
            )
            .shadow(
                color: isEnabled ? Color.black.opacity(0.20) : .clear,
                radius: isEnabled ? 1 : 0,
                x: 0,
                y: isEnabled ? 1 : 0
            )
            .opacity(configuration.isPressed ? 0.76 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

private struct ClassicButtonToneModifier: ViewModifier {
    var tone: ClassicButtonTone
    var compact: Bool
    @Environment(\.classicUIEnabled) private var isClassicUIEnabled

    @ViewBuilder
    func body(content: Content) -> some View {
        if isClassicUIEnabled {
            content.buttonStyle(ClassicButtonStyle(tone: tone, compact: compact))
        } else {
            content
        }
    }
}

private struct ClassicInlinePickerStyleModifier: ViewModifier {
    @Environment(\.classicUIEnabled) private var isClassicUIEnabled

    @ViewBuilder
    func body(content: Content) -> some View {
        if isClassicUIEnabled {
            content.pickerStyle(.wheel)
        } else {
            content.pickerStyle(.inline)
        }
    }
}

extension View {
    func classicButtonTone(_ tone: ClassicButtonTone, compact: Bool = false) -> some View {
        modifier(ClassicButtonToneModifier(tone: tone, compact: compact))
    }

    func classicInlinePickerStyle() -> some View {
        modifier(ClassicInlinePickerStyleModifier())
    }
}

#if !targetEnvironment(macCatalyst)
import UIKit

enum ClassicUIColors {
    static let switchOn = Color(red: 0.18, green: 0.40, blue: 0.73)
    static let navigation = UIColor(red: 0.48, green: 0.57, blue: 0.68, alpha: 1)
    static let navigationEdge = UIColor(red: 0.25, green: 0.29, blue: 0.34, alpha: 1)
    static let tabBar = UIColor(red: 0.08, green: 0.08, blue: 0.09, alpha: 1)
    static let tabBarUnselected = UIColor(red: 0.66, green: 0.67, blue: 0.69, alpha: 1)
    static let canvas = UIColor(red: 0.89, green: 0.90, blue: 0.92, alpha: 1)
    static let inputBorder = Color(red: 0.65, green: 0.67, blue: 0.70)
}

struct ClassicUIThemeModifier: ViewModifier {
    var isEnabled: Bool
    @AppStorage("AB_quizLibraryBackground") private var quizLibraryBackground = false
    @AppStorage("libraryBackground") private var libraryBackgroundRaw = LibraryBackgroundPreset.none.rawValue

    private var showsUniversalBackground: Bool {
        guard quizLibraryBackground || isEnabled,
              let preset = LibraryBackgroundPreset(rawValue: libraryBackgroundRaw),
              preset != .none else {
            return false
        }
        return preset != .stripes || isEnabled
    }

    @ViewBuilder
    private var themedBackground: some View {
        if showsUniversalBackground {
            LibraryBackgroundView()
                .ignoresSafeArea()
        } else {
            ClassicCanvasBackground()
                .ignoresSafeArea()
        }
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        Group {
            if isEnabled {
                content
                    .font(.custom("Helvetica Neue", size: 17, relativeTo: .body))
                    .preferredColorScheme(.light)
                    .buttonStyle(ClassicButtonStyle())
                    .pickerStyle(.wheel)
                    .toggleStyle(ClassicToggleStyle())
                    .textFieldStyle(ClassicTextFieldStyle(isEnabled: true))
                    .modifier(ClassicNavigationBarModifier(isEnabled: true))
                    .background { themedBackground }
            } else if showsUniversalBackground {
                content
                    .background {
                        LibraryBackgroundView()
                            .ignoresSafeArea()
                    }
            } else {
                content
            }
        }
        .environment(\.classicUIEnabled, isEnabled)
        .background {
            ClassicUIKitAppearanceInstaller(isEnabled: isEnabled)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}

private struct ClassicToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                ClassicToggleSwitch(isOn: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(configuration.isOn ? Text("On") : Text("Off"))
        .accessibilityAddTraits(configuration.isOn ? .isSelected : [])
    }
}

private struct ClassicToggleSwitch: View {
    var isOn: Bool

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(
                    LinearGradient(
                        colors: isOn
                            ? [ClassicUIColors.switchOn, ClassicUIColors.switchOn.opacity(0.8)]
                            : [Color(red: 0.78, green: 0.79, blue: 0.80), Color(red: 0.90, green: 0.90, blue: 0.90)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.black.opacity(0.28), lineWidth: 0.5)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(Color.white.opacity(isOn ? 0.22 : 0.72), lineWidth: 0.5)
                        .padding(0.75)
                }

            HStack(spacing: 0) {
                Text("ON")
                    .font(.custom("Helvetica Neue", size: 12, relativeTo: .caption).weight(.bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.45), radius: 0, x: 0, y: -1)
                    .opacity(isOn ? 1 : 0)

                Spacer(minLength: 0)

                Text("OFF")
                    .font(.custom("Helvetica Neue", size: 12, relativeTo: .caption).weight(.bold))
                    .foregroundStyle(Color(white: 0.48))
                    .shadow(color: .white.opacity(0.8), radius: 1, x: 0, y: 1)
                    .opacity(isOn ? 0 : 1)
            }
            .padding(.horizontal, 10)

            HStack(spacing: 0) {
                if isOn {
                    Spacer(minLength: 0)
                }

                thumb

                if !isOn {
                    Spacer(minLength: 0)
                }
            }
            .padding(2)
        }
        .frame(width: 104, height: 30)
        .accessibilityHidden(true)
    }

    private var thumb: some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(
                LinearGradient(
                    colors: [Color(red: 0.98, green: 0.98, blue: 0.98), Color(red: 0.82, green: 0.82, blue: 0.82)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay {
                RoundedRectangle(cornerRadius: 4)
                    .stroke(
                        LinearGradient(
                            colors: [Color(white: 0.54), Color(white: 0.72)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.5
                    )
            }
            .shadow(color: .black.opacity(0.28), radius: 0.5, x: 0, y: 0.5)
            .frame(width: 52, height: 26)
    }
}

struct ClassicTabBarModifier: ViewModifier {
    var isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled, #available(iOS 16.0, *) {
            content
                .toolbarBackground(Color(uiColor: ClassicUIColors.tabBar), for: .tabBar)
                .toolbarBackground(.visible, for: .tabBar)
                .toolbarColorScheme(.dark, for: .tabBar)
        } else {
            content
        }
    }
}

struct ClassicTabBarHostModifier: ViewModifier {
    var isEnabled: Bool
    var items: [ClassicTabItem]
    @Binding var selection: Int
    @State private var hasHinge = false
    @State private var hasBottomRightCameraOcclusion = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *), isEnabled {
            hostedContent(
                content
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        ClassicIPodTabBar(
                            items: items,
                            selection: $selection,
                            extendsTabsAcrossSafeArea: hasHinge && !hasBottomRightCameraOcclusion
                        )
                    }
            )
        } else {
            content.modifier(ClassicTabBarModifier(isEnabled: isEnabled))
        }
    }

    @ViewBuilder
    private func hostedContent(_ content: some View) -> some View {
        if #available(iOS 27.1, *) {
            content
                .background {
                    ClassicTabBarDuoObserver(
                        hasHinge: $hasHinge,
                        hasBottomRightCameraOcclusion: $hasBottomRightCameraOcclusion
                    )
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
        } else {
            content
        }
    }
}

@available(iOS 27.1, *)
private struct ClassicTabBarDuoObserver: UIViewRepresentable {
    @Binding var hasHinge: Bool
    @Binding var hasBottomRightCameraOcclusion: Bool

    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.onChange = { newHasHinge, newHasBottomRightOcclusion in
            DispatchQueue.main.async {
                if hasHinge != newHasHinge {
                    hasHinge = newHasHinge
                }
                if hasBottomRightCameraOcclusion != newHasBottomRightOcclusion {
                    hasBottomRightCameraOcclusion = newHasBottomRightOcclusion
                }
            }
        }
        return view
    }

    func updateUIView(_ uiView: ObserverView, context: Context) {
        uiView.evaluate()
    }

    final class ObserverView: UIView {
        var onChange: ((Bool, Bool) -> Void)?
        private var currentHasHinge = false
        private var lastReportedHinge: Bool?
        private var lastReportedBottomRightOcclusion: Bool?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
            let hingeInteraction = UIHingeInteraction { [weak self] _, update in
                guard let self else { return }
                self.currentHasHinge = update.hinge != nil
                self.evaluate()
            }
            addInteraction(hingeInteraction)
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            evaluate()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            evaluate()
        }

        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            evaluate()
        }

        func evaluate() {
            guard let window else { return }
            let bounds = window.bounds
            let tabBarTop = bounds.height - (57 + window.safeAreaInsets.bottom)
            let occlusions = window.reservedRegions(kind: .occlusion)
            let hasBottomRightOcclusion = occlusions.contains { region in
                region.isActive
                    && region.frame.midX > bounds.midX
                    && region.frame.maxY >= tabBarTop
            }
            if lastReportedHinge != currentHasHinge || lastReportedBottomRightOcclusion != hasBottomRightOcclusion {
                lastReportedHinge = currentHasHinge
                lastReportedBottomRightOcclusion = hasBottomRightOcclusion
                onChange?(currentHasHinge, hasBottomRightOcclusion)
            }
        }
    }
}

struct ClassicTabBarContentModifier: ViewModifier {
    var isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 16.0, *), isEnabled {
            content.toolbar(.hidden, for: .tabBar)
        } else {
            content
        }
    }
}

private struct ClassicIPodTabBar: View {
    var items: [ClassicTabItem]
    @Binding var selection: Int
    var extendsTabsAcrossSafeArea = false

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                ClassicIPodTabButton(
                    item: item,
                    isSelected: selection == item.id
                ) {
                    selection = item.id
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 55, maxHeight: 55)
        .ignoresSafeArea(.container, edges: extendsTabsAcrossSafeArea ? .horizontal : [])
        .frame(height: 57)
        .background {
            LinearGradient(
                stops: [
                    .init(color: .black, location: 0),
                    .init(color: Color(white: 0.33), location: 0.02),
                    .init(color: Color(white: 0.23), location: 0.04),
                    .init(color: Color(white: 0.11), location: 0.5),
                    .init(color: Color(white: 0.03), location: 0.51),
                    .init(color: Color(white: 0.03), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(.container, edges: [.bottom, .horizontal])
        }
        .overlay(alignment: .top) {
            Color.white.opacity(0.24)
                .frame(height: 0.5)
                .ignoresSafeArea(.container, edges: .horizontal)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct ClassicIPodTabButton: View {
    var item: ClassicTabItem
    var isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: item.systemImage)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(
                        isSelected
                            ? Color.accentColor
                            : Color(uiColor: ClassicUIColors.tabBarUnselected)
                    )
                    .frame(maxWidth: .infinity)
                    .frame(height: 30)

                Text(item.title)
                    .font(.custom("Helvetica Neue", size: 11, relativeTo: .caption).weight(.bold))
                    .foregroundStyle(isSelected ? Color.white : Color(uiColor: ClassicUIColors.tabBarUnselected))
                    .lineLimit(1)
                    .minimumScaleFactor(0.62)
                    .frame(maxWidth: .infinity)
            }
            .frame(maxWidth: .infinity, minHeight: 55, maxHeight: 55)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.1))
                        .padding(2)
                        .blendMode(.screen)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(item.title))
        .accessibilityValue(isSelected ? Text("Selected") : Text("Not selected"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ClassicNavigationBarModifier: ViewModifier {
    var isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled, #available(iOS 16.0, *) {
            content
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        } else {
            content
        }
    }
}

private struct ClassicCanvasBackground: View {
    var body: some View {
        LinearGradient(
            stops: [
                .init(color: Color(red: 0.89, green: 0.90, blue: 0.92), location: 0),
                .init(color: Color(red: 0.89, green: 0.90, blue: 0.92), location: 0.5),
                .init(color: .white, location: 0.5),
                .init(color: .white, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}

private struct ClassicTextFieldStyle: TextFieldStyle {
    var isEnabled: Bool

    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(isEnabled ? .custom("Helvetica Neue", size: 17, relativeTo: .body) : nil)
            .padding(.horizontal, isEnabled ? 8 : 0)
            .padding(.vertical, isEnabled ? 5 : 0)
            .background {
                RoundedRectangle(cornerRadius: 7)
                    .fill(Color.white)
                    .opacity(isEnabled ? 1 : 0)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 7)
                    .stroke(isEnabled ? ClassicUIColors.inputBorder : .clear, lineWidth: isEnabled ? 0.8 : 0)
            }
            .shadow(
                color: isEnabled ? Color.black.opacity(0.12) : .clear,
                radius: isEnabled ? 1 : 0,
                x: 0,
                y: isEnabled ? 1 : 0
            )
    }
}

private struct ClassicUIKitAppearanceInstaller: UIViewRepresentable {
    var isEnabled: Bool

    final class Coordinator {
        var lastEnabled: Bool?
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        guard context.coordinator.lastEnabled != isEnabled else { return }
        context.coordinator.lastEnabled = isEnabled
        ClassicUIKitAppearance.apply(isEnabled: isEnabled)
    }
}

@MainActor
private enum ClassicUIKitAppearance {
    private static var titleAttributes: [NSAttributedString.Key: Any] {
        [
            .foregroundColor: UIColor.white,
            .font: UIFont(name: "HelveticaNeue-Bold", size: 17) ?? UIFont.boldSystemFont(ofSize: 17)
        ]
    }

    private static var tabAttributes: [NSAttributedString.Key: Any] {
        [
            .font: UIFont(name: "HelveticaNeue-Bold", size: 10) ?? UIFont.boldSystemFont(ofSize: 10)
        ]
    }

    private static var barButtonTitleAttributes: [NSAttributedString.Key: Any] {
        [
            .font: UIFont(name: "HelveticaNeue-Bold", size: 17) ?? UIFont.boldSystemFont(ofSize: 17)
        ]
    }

    private static var unselectedTabAttributes: [NSAttributedString.Key: Any] {
        [
            .foregroundColor: ClassicUIColors.tabBarUnselected,
            .font: UIFont(name: "HelveticaNeue-Bold", size: 10) ?? UIFont.boldSystemFont(ofSize: 10)
        ]
    }

    private static func navigationAppearance(isEnabled: Bool) -> UINavigationBarAppearance {
        let appearance = UINavigationBarAppearance()
        if isEnabled {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = ClassicUIColors.navigation
            appearance.backgroundImage = UIImage(named: "ClassicToolbar")
            appearance.backgroundImageContentMode = .scaleToFill
            appearance.shadowColor = .clear
            appearance.titleTextAttributes = titleAttributes
            appearance.largeTitleTextAttributes = titleAttributes
        } else {
            appearance.configureWithDefaultBackground()
        }
        return appearance
    }

    private static func tabBarAppearance(isEnabled: Bool) -> UITabBarAppearance {
        let appearance = UITabBarAppearance()
        if isEnabled {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = ClassicUIColors.tabBar
            appearance.shadowColor = UIColor(white: 0.42, alpha: 1)
            appearance.stackedLayoutAppearance = tabItemAppearance(isEnabled: true)
            appearance.inlineLayoutAppearance = tabItemAppearance(isEnabled: true)
            appearance.compactInlineLayoutAppearance = tabItemAppearance(isEnabled: true)
        } else {
            appearance.configureWithDefaultBackground()
        }
        return appearance
    }

    private static func tabItemAppearance(isEnabled: Bool) -> UITabBarItemAppearance {
        let item = UITabBarItemAppearance()
        if isEnabled {
            item.normal.iconColor = ClassicUIColors.tabBarUnselected
            item.normal.titleTextAttributes = unselectedTabAttributes
            item.selected.iconColor = nil
            item.selected.titleTextAttributes = tabAttributes
        }
        return item
    }

    private static func toolbarAppearance(isEnabled: Bool) -> UIToolbarAppearance {
        let appearance = UIToolbarAppearance()
        if isEnabled {
            appearance.configureWithOpaqueBackground()
            appearance.backgroundColor = ClassicUIColors.navigation
            appearance.backgroundImage = UIImage(named: "ClassicToolbar")
            appearance.backgroundImageContentMode = .scaleToFill
            appearance.shadowColor = .clear
        } else {
            appearance.configureWithDefaultBackground()
        }
        return appearance
    }

    static func apply(isEnabled: Bool) {
        let navigation = navigationAppearance(isEnabled: isEnabled)
        UINavigationBar.appearance().standardAppearance = navigation
        UINavigationBar.appearance().compactAppearance = navigation
        UINavigationBar.appearance().scrollEdgeAppearance = navigation
        if #available(iOS 15.0, *) {
            UINavigationBar.appearance().compactScrollEdgeAppearance = navigation
        }
        UINavigationBar.appearance().tintColor = nil

        UIBarButtonItem.appearance().setTitleTextAttributes(isEnabled ? barButtonTitleAttributes : nil, for: .normal)

        let tabBar = tabBarAppearance(isEnabled: isEnabled)
        UITabBar.appearance().standardAppearance = tabBar
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabBar
        }
        UITabBar.appearance().tintColor = nil
        UITabBar.appearance().unselectedItemTintColor = isEnabled ? ClassicUIColors.tabBarUnselected : nil
        UITabBar.appearance().isTranslucent = !isEnabled

        let toolbar = toolbarAppearance(isEnabled: isEnabled)
        UIToolbar.appearance().standardAppearance = toolbar
        if #available(iOS 15.0, *) {
            UIToolbar.appearance().compactAppearance = toolbar
            UIToolbar.appearance().scrollEdgeAppearance = toolbar
        }

        UISwitch.appearance().onTintColor = isEnabled ? UIColor(red: 0.28, green: 0.66, blue: 0.38, alpha: 1) : nil
        UISlider.appearance().minimumTrackTintColor = nil
        UISlider.appearance().maximumTrackTintColor = isEnabled ? UIColor(white: 0.70, alpha: 1) : nil
        UISegmentedControl.appearance().selectedSegmentTintColor = nil
        UIPageControl.appearance().currentPageIndicatorTintColor = nil
        UISearchBar.appearance().barTintColor = isEnabled ? ClassicUIColors.navigation : nil
        UISearchBar.appearance().tintColor = nil
        UITableView.appearance().backgroundColor = isEnabled ? .clear : nil
        UITableView.appearance().separatorColor = isEnabled ? UIColor(white: 0.67, alpha: 1) : nil
    }

    static func apply(to rootView: UIView, isEnabled: Bool) {
        var stack = [rootView]
        while let view = stack.popLast() {
            if let navigationBar = view as? UINavigationBar {
                let appearance = navigationAppearance(isEnabled: isEnabled)
                navigationBar.standardAppearance = appearance
                navigationBar.compactAppearance = appearance
                navigationBar.scrollEdgeAppearance = appearance
                if #available(iOS 15.0, *) {
                    navigationBar.compactScrollEdgeAppearance = appearance
                }
                navigationBar.tintColor = nil
            } else if let tabBar = view as? UITabBar {
                let appearance = tabBarAppearance(isEnabled: isEnabled)
                tabBar.standardAppearance = appearance
                if #available(iOS 15.0, *) {
                    tabBar.scrollEdgeAppearance = appearance
                }
                tabBar.tintColor = nil
                tabBar.unselectedItemTintColor = isEnabled ? ClassicUIColors.tabBarUnselected : nil
                tabBar.isTranslucent = !isEnabled
            } else if let toolbar = view as? UIToolbar {
                let appearance = toolbarAppearance(isEnabled: isEnabled)
                toolbar.standardAppearance = appearance
                if #available(iOS 15.0, *) {
                    toolbar.compactAppearance = appearance
                    toolbar.scrollEdgeAppearance = appearance
                }
            } else if let toggle = view as? UISwitch {
                toggle.onTintColor = isEnabled ? UIColor(red: 0.28, green: 0.66, blue: 0.38, alpha: 1) : nil
            } else if let slider = view as? UISlider {
                slider.minimumTrackTintColor = nil
                slider.maximumTrackTintColor = isEnabled ? UIColor(white: 0.70, alpha: 1) : nil
            } else if let segmented = view as? UISegmentedControl {
                segmented.selectedSegmentTintColor = nil
            } else if let pageControl = view as? UIPageControl {
                pageControl.currentPageIndicatorTintColor = nil
            } else if let searchBar = view as? UISearchBar {
                searchBar.barTintColor = isEnabled ? ClassicUIColors.navigation : nil
                searchBar.tintColor = nil
            } else if let textField = view as? UITextField {
                textField.tintColor = nil
            } else if let textView = view as? UITextView {
                textView.tintColor = nil
            } else if let tableView = view as? UITableView {
                tableView.backgroundColor = isEnabled ? .clear : nil
                tableView.separatorColor = isEnabled ? UIColor(white: 0.67, alpha: 1) : nil
            }
            stack.append(contentsOf: view.subviews)
        }
    }
}
#else
struct ClassicTabBarModifier: ViewModifier {
    var isEnabled: Bool

    func body(content: Content) -> some View {
        content
    }
}

struct ClassicTabBarHostModifier: ViewModifier {
    var isEnabled: Bool
    var items: [ClassicTabItem]
    @Binding var selection: Int

    func body(content: Content) -> some View {
        content
    }
}

struct ClassicTabBarContentModifier: ViewModifier {
    var isEnabled: Bool

    func body(content: Content) -> some View {
        content
    }
}
#endif
