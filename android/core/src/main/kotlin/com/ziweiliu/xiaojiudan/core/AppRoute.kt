package com.ziweiliu.xiaojiudan.core

import java.net.URI

/** Only documented app destinations are accepted from external intents. */
sealed interface AppRoute {
    data class Tab(val id: String, val collection: String = "") : AppRoute
    data class Drink(val id: String, val follow: Boolean = false) : AppRoute

    companion object {
        fun parse(raw: String): AppRoute? = runCatching {
            if (raw.length > 2048) return null
            val uri = URI(raw)
            if (uri.userInfo != null || uri.port != -1) return null
            val parts = uri.path.orEmpty().split('/').filter(String::isNotEmpty)
            val scheme = uri.scheme?.lowercase()
            val host = uri.host?.lowercase()
            val id = parts.lastOrNull()?.takeIf { it.matches(Regex("[A-Za-z0-9_-]{1,200}")) } ?: return null
            when {
                scheme == "https" && host == "menulet.app" && uri.path == "/r/$id" -> Drink(id)
                scheme == "xiaojiudan" && uri.path == "/$id" -> when (host) {
                    "recipe" -> Drink(id)
                    "follow" -> Drink(id, true)
                    "tab" -> when (id) {
                        "tonight" -> Tab("menu", "tonight")
                        "menu", "cabinet", "drinkMenus", "journal", "search" -> Tab(id)
                        else -> null
                    }
                    else -> null
                }
                else -> null
            }
        }.getOrNull()
    }
}
