import Foundation
import Testing
@testable import Catalog

struct MarketTests {
    @Test func drinkingAgeFollowsTheRegion() {
        for (region, age) in ["US": 21, "PR": 21, "GU": 21, "MY": 21, "ID": 21, "QA": 21, "KZ": 21, "JP": 20, "TH": 20, "IS": 20,
                              "PY": 20, "LT": 20, "KR": 19, "CN": 18, "DE": 18, "MX": 18, "GB": 18] {
            #expect(Market.drinkingAge(in: region) == age, "\(region)")
        }
    }

    /// Ages set by state, province or emirate, and regions nobody checked, name no age rather than one that may be too low.
    @Test func noAgeWhereItDiffersWithinTheRegionOrIsUnchecked() {
        for region in ["IN", "CA", "AE", "SA", "EG", "SE", "ZZ", nil] as [String?] {
            #expect(Market.drinkingAge(in: region) == nil, "\(region ?? "nil")")
        }
    }

    @Test func regionIsTheSystemCountryNotTheLanguage() {
        #expect(Market.region(of: Locale(identifier: "es_US")) == "US")
        #expect(Market.region(of: Locale(identifier: "en_JP")) == "JP")
        for unknown in ["en", "en_001", "es_419", "en_150"] {
            #expect(Market.region(of: Locale(identifier: unknown)) == nil, "\(unknown)")
        }
    }

    @Test func eastAsia() {
        for region in ["CN", "TW", "HK", "MO", "JP", "KR"] { #expect(Market.isEastAsia(region)) }
        for region in ["US", "SG", "TH", "GB"] as [String?] + [nil] { #expect(!Market.isEastAsia(region)) }
    }
}
