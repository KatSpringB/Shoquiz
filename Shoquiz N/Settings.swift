import SwiftUI

class Settings: ObservableObject {
    @Published var username: String = ""
    @Published var isDarkModeEnabled: Bool = false
    @Published var notificationsEnabled: Bool = true
    
    init() { }
}
