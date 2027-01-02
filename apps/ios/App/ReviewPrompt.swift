import StoreKit

enum ReviewPrompt {
    /// Where StoreKit never shows its rating dialog.
    static var isTestFlight: Bool {
        get async {
            guard case .verified(let transaction) = try? await AppTransaction.shared else { return false }
            return transaction.environment == .sandbox
        }
    }
}
