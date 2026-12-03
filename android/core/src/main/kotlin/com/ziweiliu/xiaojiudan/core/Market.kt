package com.ziweiliu.xiaojiudan.core

/** Matches iOS Market's product copy. The caller supplies the system region, never the app language. */
object Market {
    fun drinkingAge(region: String?): Int? = when (region?.uppercase()) {
        "US", "PR", "GU", "AS", "MP", "MY", "ID", "LK", "KZ", "QA", "OM", "BH" -> 21
        "JP", "TH", "IS", "PY", "LT" -> 20
        "KR" -> 19
        "CN", "TW", "HK", "MO", "VN", "PH", "SG", "AU", "NZ", "ZA", "GB", "IE", "FR", "BE", "CH", "DE", "AT", "NL", "IT",
        "ES", "PT", "PL", "RU", "UA", "TR", "MX", "BR", "AR", "CL", "CO", "PE" -> 18
        else -> null
    }

    /** Home collections follow the East Asian order there (iOS `Market.isEastAsia`). */
    fun isEastAsia(region: String?): Boolean = region?.uppercase() in setOf("CN", "TW", "HK", "MO", "JP", "KR")
}
