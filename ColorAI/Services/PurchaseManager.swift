import Foundation

#if canImport(RevenueCat)
import RevenueCat
#endif

/// Store identifiers shared between the RevenueCat dashboard configuration and the app.
/// `entitlementIdentifier` must match the entitlement created in RevenueCat that is
/// attached to the weekly auto-renewable subscription product in App Store Connect.
public enum StoreConstants {
    public static let revenueCatAPIKey = "appl_REPLACE_WITH_REVENUECAT_PUBLIC_SDK_KEY"
    public static let entitlementIdentifier = "premium"
    public static let weeklyProductIdentifier = "com.coloraistudio.ColorAI.weekly"
}

/// Everything the rest of the app needs from the purchase layer, kept as a protocol so
/// views and view models depend on an abstraction rather than the concrete RevenueCat
/// (or stub) implementation — this is what lets `PuzzleGenerationService` hard-gate
/// generation on `isEntitled` without ever importing RevenueCat itself.
@MainActor
public protocol EntitlementProviding: AnyObject, ObservableObject {
    var isEntitled: Bool { get }
    var isLoadingOffering: Bool { get }
    var weeklyPriceString: String? { get }
    var lastErrorMessage: String? { get }

    func refreshEntitlements() async
    func loadOfferings() async
    func purchaseWeeklyPlan() async throws
    func restorePurchases() async throws
}

public enum PurchaseError: Error, LocalizedError {
    case offeringUnavailable
    case userCancelled
    case storeUnavailable
    case underlying(String)

    public var errorDescription: String? {
        switch self {
        case .offeringUnavailable:
            return "The subscription plan isn't available right now. Please try again shortly."
        case .userCancelled:
            return "Purchase cancelled."
        case .storeUnavailable:
            return "The App Store is unavailable on this build. Purchases require a build linked against RevenueCat."
        case .underlying(let message):
            return message
        }
    }
}

#if canImport(RevenueCat)

/// Production purchase manager backed by RevenueCat. Every operation that would cost the
/// business money downstream — namely, `PuzzleGenerationService` invoking the AI
/// pipeline — checks `isEntitled` first; this type owns being the single source of
/// truth for that flag.
@MainActor
public final class RevenueCatPurchaseManager: NSObject, ObservableObject, EntitlementProviding {
    @Published public private(set) var isEntitled: Bool = false
    @Published public private(set) var isLoadingOffering: Bool = false
    @Published public private(set) var weeklyPriceString: String?
    @Published public var lastErrorMessage: String?

    private var weeklyPackage: Package?
    private var didConfigure = false

    public override init() {
        super.init()
    }

    /// Call once, early in app launch, before any entitlement check.
    ///
    /// DEBUG builds, and Release builds compiled with the `INTERNAL_BUILD` condition, skip
    /// RevenueCat entirely and grant entitlement immediately. That is what lets an internal
    /// TestFlight or sideloaded build be fully exercised — photo picker through puzzle
    /// generation — before any App Store Connect subscription product or live RevenueCat
    /// API key exists. Public App Store builds define neither flag and therefore always go
    /// through the real purchase flow below.
    public func configure() {
        guard !didConfigure else { return }
        didConfigure = true
        #if DEBUG || INTERNAL_BUILD
        isEntitled = true
        #else
        Purchases.logLevel = .warn
        Purchases.configure(withAPIKey: StoreConstants.revenueCatAPIKey)
        Purchases.shared.delegate = self
        #endif
    }

    public func refreshEntitlements() async {
        #if DEBUG || INTERNAL_BUILD
        isEntitled = true
        #else
        do {
            let customerInfo = try await Purchases.shared.customerInfo()
            applyEntitlement(from: customerInfo)
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    public func loadOfferings() async {
        #if DEBUG || INTERNAL_BUILD
        weeklyPriceString = "$2.99 (internal build — no real purchase)"
        #else
        isLoadingOffering = true
        defer { isLoadingOffering = false }
        do {
            let offerings = try await Purchases.shared.offerings()
            let package = offerings.current?.weekly
                ?? offerings.current?.availablePackages.first { $0.packageType == .weekly }
            weeklyPackage = package
            weeklyPriceString = package?.storeProduct.localizedPriceString
        } catch {
            lastErrorMessage = error.localizedDescription
        }
        #endif
    }

    public func purchaseWeeklyPlan() async throws {
        #if DEBUG || INTERNAL_BUILD
        isEntitled = true
        #else
        if weeklyPackage == nil {
            await loadOfferings()
        }
        guard let package = weeklyPackage else {
            throw PurchaseError.offeringUnavailable
        }

        do {
            let result = try await Purchases.shared.purchase(package: package)
            if result.userCancelled {
                throw PurchaseError.userCancelled
            }
            applyEntitlement(from: result.customerInfo)
        } catch let purchaseError as PurchaseError {
            throw purchaseError
        } catch {
            throw PurchaseError.underlying(error.localizedDescription)
        }
        #endif
    }

    public func restorePurchases() async throws {
        #if DEBUG || INTERNAL_BUILD
        isEntitled = true
        #else
        do {
            let customerInfo = try await Purchases.shared.restorePurchases()
            applyEntitlement(from: customerInfo)
        } catch {
            throw PurchaseError.underlying(error.localizedDescription)
        }
        #endif
    }

    private func applyEntitlement(from customerInfo: CustomerInfo) {
        isEntitled = customerInfo.entitlements[StoreConstants.entitlementIdentifier]?.isActive == true
    }
}

extension RevenueCatPurchaseManager: PurchasesDelegate {
    nonisolated public func purchases(_ purchases: Purchases, receivedUpdated customerInfo: CustomerInfo) {
        Task { @MainActor in
            self.applyEntitlement(from: customerInfo)
        }
    }
}

#else

/// Compile-time fallback used only when the RevenueCat SPM package hasn't been resolved
/// yet (e.g. a fresh checkout before `xcodegen generate` + package resolution runs).
/// Entitlement is always false and purchases fail loudly rather than silently granting
/// access — the app never falls back to "assume paid" on a missing dependency.
@MainActor
public final class RevenueCatPurchaseManager: NSObject, ObservableObject, EntitlementProviding {
    @Published public private(set) var isEntitled: Bool = false
    @Published public private(set) var isLoadingOffering: Bool = false
    @Published public private(set) var weeklyPriceString: String? = nil
    @Published public var lastErrorMessage: String? = "RevenueCat is not linked in this build."

    public func configure() {}
    public func refreshEntitlements() async {}
    public func loadOfferings() async {}

    public func purchaseWeeklyPlan() async throws {
        throw PurchaseError.storeUnavailable
    }

    public func restorePurchases() async throws {
        throw PurchaseError.storeUnavailable
    }
}

#endif
