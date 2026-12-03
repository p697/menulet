import Catalog
import Engine
import Observation
import OSLog
import StoreKit

/// Entitlements come only from verified StoreKit transactions, including its signed on-device cache when offline.
/// No editable defaults flag, iCloud record or backup can grant a purchase.
@MainActor @Observable
final class PlusStore {
    enum Action { case purchase, restore }
    private(set) var hasPlus = false
    private(set) var checkedEntitlements = false
    private(set) var product: StoreKit.Product?
    private static let catalogLog = Logger(subsystem: "com.ziweiliu.xiaojiudan", category: "PlusCatalog")
    private var productRequest: Task<Void, Never>?
    var loadingProduct: Bool { productRequest != nil }
    private(set) var action: Action?
    private(set) var message: String?
    private(set) var productUnavailable = false
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var refreshVersion = 0

    var isBusy: Bool { action != nil }

    func start() async {
        if listener == nil {
            listener = Task { [weak self] in
                for await result in Transaction.updates {
                    guard !Task.isCancelled else { return }
                    guard case .verified(let transaction) = result,
                          transaction.productID == PlusAccess.productID,
                          transaction.productType == .nonConsumable else { continue }
                    self?.apply(transaction)
                    await transaction.finish()
                }
            }
        }
        await refreshEntitlements()
    }

    deinit { listener?.cancel() }

    /// A verified purchase/update is authoritative immediately. The current-entitlements sequence can lag
    /// behind purchase() returning; invalidate older scans so they cannot briefly re-lock a paid feature.
    private func apply(_ transaction: StoreKit.Transaction) {
        refreshVersion += 1
        hasPlus = transaction.revocationDate == nil && !transaction.isUpgraded
        checkedEntitlements = true
        if hasPlus { message = nil }
    }

    func refreshEntitlements() async {
        refreshVersion += 1
        let version = refreshVersion
        var entitled = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  transaction.productID == PlusAccess.productID,
                  transaction.productType == .nonConsumable,
                  transaction.revocationDate == nil, !transaction.isUpgraded else { continue }
            entitled = true
        }
        guard version == refreshVersion else { return }
        hasPlus = entitled
        checkedEntitlements = true
    }

    /// All visible paywalls share one lookup. Closing a sheet cannot cancel a lookup needed by its replacement.
    func loadProduct(using lookup: @escaping @MainActor () async throws -> [StoreKit.Product] = {
        try await StoreKit.Product.products(for: [PlusAccess.productID])
    }) async {
        if let productRequest {
            await productRequest.value
            return
        }
        productUnavailable = false
        product = nil
        let request = Task {
            defer { productRequest = nil }
            for attempt in 1...2 {
                let reason: String
                do {
                    let products = try await lookup()
                    if let match = products.first(where: { $0.id == PlusAccess.productID && $0.type == .nonConsumable }) {
                        product = match
                        return
                    }
                    reason = products.isEmpty ? "empty_catalog" : "unexpected_product"
                } catch {
                    let error = error as NSError
                    reason = "\(error.domain)/\(error.code)"
                }
                let country = await Storefront.current?.countryCode ?? "unknown"
                Self.catalogLog.error("StoreKit lookup attempt=\(attempt) storefront=\(country, privacy: .public) reason=\(reason, privacy: .public)")
                if attempt == 1 {
                    try? await Task.sleep(for: .seconds(1))
                }
            }
            productUnavailable = true
        }
        productRequest = request
        await request.value
    }

    func purchase() async {
        guard action == nil, !hasPlus, let product, !productUnavailable else { return }
        action = .purchase
        message = nil
        defer { action = nil }
        await refreshEntitlements()
        guard !hasPlus else { return }
        do {
            ProductAnalytics.capture(.checkout)
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result,
                      transaction.productID == PlusAccess.productID,
                      transaction.productType == .nonConsumable,
                      transaction.revocationDate == nil else {
                    message = L10n.tr("暂时无法验证购买，请稍后恢复购买。")
                    return
                }
                apply(transaction)
                if hasPlus { ProductAnalytics.capture(.purchased) }
                await transaction.finish()
                if !hasPlus { message = L10n.tr("暂时无法验证购买，请稍后恢复购买。") }
            case .userCancelled:
                break
            case .pending:
                message = L10n.tr("购买正在等待批准，完成后会自动解锁。")
            @unknown default:
                message = L10n.tr("购买未完成，请稍后重试。")
            }
        } catch StoreKitError.userCancelled {
            // A cancelled Apple sheet is a choice, not a purchase failure.
        } catch {
            message = L10n.tr("购买未完成，请稍后重试。")
        }
    }

    /// Only a deliberate tap calls sync, because Apple may ask the user to authenticate.
    func restore() async {
        guard action == nil else { return }
        action = .restore
        message = nil
        defer { action = nil }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            message = hasPlus ? L10n.tr("购买已恢复。") : L10n.tr("这个 Apple 账户下还没有这项购买。")
        } catch {
            message = L10n.tr("恢复购买未完成，请检查网络后重试。")
        }
    }
}
