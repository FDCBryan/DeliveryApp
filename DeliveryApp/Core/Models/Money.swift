import Foundation

nonisolated enum AppConfig {
    /// Philippine peso (decided 2026-12-01). Keep in step with the web portal's CURRENCY.
    static let currencyCode = "PHP"
    /// Formats prices the Philippine way ("₱1,234.50") whatever the phone's own language/region.
    static let currencyLocale = Locale(identifier: "en_PH")
}

/// Amounts are stored as `Int` in minor units (centavos) to avoid floating-point rounding.
nonisolated enum Money {
    static func format(_ minorUnits: Int, currencyCode: String = AppConfig.currencyCode) -> String {
        (Decimal(minorUnits) / 100).formatted(.currency(code: currencyCode).locale(AppConfig.currencyLocale))
    }
}
