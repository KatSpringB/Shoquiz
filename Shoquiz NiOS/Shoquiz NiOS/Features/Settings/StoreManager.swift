//
//  StoreManager.swift
//  StoreManager
//
//  Created by kat on 10/29/26.
//


import StoreKit
import Combine

@MainActor
final class StoreManager: ObservableObject {
    static let shared = StoreManager()

    /// Must match the Product ID in App Store Connect AND your .storekit file exactly
    static let plusID = "ido.ShoquizNiOS.plus"

    @Published private(set) var product: Product?
    @Published private(set) var isPlus = false
    @Published private(set) var isWorking = false
    @Published var errorMessage: String?

    private var updatesTask: Task<Void, Never>?

    private init() {
        isPlus = ShoquizBuildMode.isSideStore
        updatesTask = ShoquizBuildMode.isSideStore ? nil : listenForTransactions()
        guard !ShoquizBuildMode.isSideStore else { return }
        Task {
            await loadProduct()
            await refreshEntitlements()
        }
    }

    // MARK: - Loading

    func loadProduct() async {
        guard !ShoquizBuildMode.isSideStore else { return }
        do {
            let products = try await Product.products(for: [Self.plusID])
            product = products.first
            if product == nil {
                errorMessage = "Shoquiz+ isn't available right now. Try again later."
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Entitlements

    func refreshEntitlements() async {
        guard !ShoquizBuildMode.isSideStore else {
            isPlus = true
            return
        }
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let t) = result,
               t.productID == Self.plusID,
               t.revocationDate == nil {
                owned = true
            }
        }
        isPlus = owned
    }

    // MARK: - Purchase / Restore

    func purchase() async {
        guard !ShoquizBuildMode.isSideStore else { return }
        guard let product else {
            await loadProduct()
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                } else {
                    errorMessage = "The purchase couldn't be verified."
                }
            case .pending:
                errorMessage = "Your purchase is pending approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restore() async {
        guard !ShoquizBuildMode.isSideStore else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: - Transaction listener (Ask to Buy, refunds, purchases from other devices)

    private func listenForTransactions() -> Task<Void, Never> {
        Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
    }
}
