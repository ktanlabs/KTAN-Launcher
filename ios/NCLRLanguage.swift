import Foundation
import Combine

/// Re-renders SwiftUI pages when the interface language changes, so switching
/// between Turkish and English never needs a restart.
final class NCLRLanguageModel: ObservableObject {
    static let shared = NCLRLanguageModel()
    @Published private(set) var revision = 0

    private init() {
        NotificationCenter.default.addObserver(
            forName: Notification.Name(NCLRLanguageDidChangeNotification),
            object: nil, queue: .main
        ) { [weak self] _ in
            self?.revision += 1
        }
    }
}
