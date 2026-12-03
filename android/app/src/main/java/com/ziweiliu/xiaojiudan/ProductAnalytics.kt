package com.ziweiliu.xiaojiudan

import android.content.Context
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.ArrayBlockingQueue
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit

enum class ProductEvent(val wireName: String, val oncePerProcess: Boolean = false) {
    OPENED("app_opened", true), ONBOARDING("onboarding_completed"), RECIPE("first_recipe_viewed", true),
    JOURNAL("journal_entry_created"), PAYWALL("paywall_viewed", true), CHECKOUT("checkout_started"), PURCHASED("purchase_completed")
}

object ProductAnalytics {
    private val sender = ThreadPoolExecutor(0, 1, 10, TimeUnit.SECONDS, ArrayBlockingQueue<Runnable>(8),
        ThreadPoolExecutor.DiscardPolicy())
    private val seen = mutableSetOf<ProductEvent>()
    private var app: Context? = null

    fun start(context: Context) {
        if (BuildConfig.DEBUG || BuildConfig.POSTHOG_TOKEN.isEmpty()) return
        app = context.applicationContext
        capture(ProductEvent.OPENED)
    }

    @Synchronized fun capture(event: ProductEvent) {
        val context = app ?: return
        if (event.oncePerProcess && !seen.add(event)) return
        sender.execute {
            runCatching {
                val prefs = context.getSharedPreferences("menulet_analytics", Context.MODE_PRIVATE)
                val id = prefs.getString("id", null) ?: UUID.randomUUID().toString().also { prefs.edit().putString("id", it).apply() }
                val properties = JSONObject().put("distinct_id", id).put("platform", "android")
                    .put("app_version", BuildConfig.VERSION_NAME).put("\$process_person_profile", false).put("\$geoip_disable", true)
                val body = JSONObject().put("api_key", BuildConfig.POSTHOG_TOKEN)
                    .put("event", event.wireName).put("properties", properties)
                val connection = URL("https://us.i.posthog.com/i/v0/e/").openConnection() as HttpURLConnection
                try {
                    connection.instanceFollowRedirects = false
                    connection.requestMethod = "POST"
                    connection.doOutput = true
                    connection.connectTimeout = 4000
                    connection.readTimeout = 4000
                    connection.setRequestProperty("Content-Type", "application/json")
                    connection.outputStream.use { it.write(body.toString().toByteArray()) }
                    connection.responseCode
                } finally { connection.disconnect() }
            }
        }
    }
}
