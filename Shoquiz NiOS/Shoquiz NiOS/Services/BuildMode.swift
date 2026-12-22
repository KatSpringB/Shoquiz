import Foundation

/// Distribution-specific behavior selected in `ShoquizBuild.xcconfig`.
enum ShoquizBuildMode {
    case appStore
    case sideStore

    static let current: ShoquizBuildMode = {
        let value = Bundle.main.infoDictionary?["ShoquizBuildMode"] as? String
        return value?.lowercased() == "sidestore" ? .sideStore : .appStore
    }()

    static var isSideStore: Bool { current == .sideStore }
}
