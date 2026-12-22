import SwiftUI

enum ShoquizGlassEffectKind {
    case regular
    case interactive
    case accentTinted
}

extension View {
    @ViewBuilder
    func shoquizGlassEffect<S: InsettableShape, F: ShapeStyle>(
        _ kind: ShoquizGlassEffectKind,
        in shape: S,
        fallback: F
    ) -> some View {
        if #available(iOS 26.0, *) {
            switch kind {
            case .regular:
                self.glassEffect(.regular, in: shape)
            case .interactive:
                self.glassEffect(.regular.interactive(), in: shape)
            case .accentTinted:
                self.glassEffect(.regular.tint(.accentColor), in: shape)
            }
        } else {
            self.background(fallback, in: shape)
        }
    }

    @ViewBuilder
    func shoquizGlassButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
    }

    @ViewBuilder
    func shoquizGlassProminentButtonStyle() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
    }
}
