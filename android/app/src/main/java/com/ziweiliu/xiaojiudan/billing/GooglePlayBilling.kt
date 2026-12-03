package com.ziweiliu.xiaojiudan.billing

import android.app.Activity
import android.app.Application
import android.os.Bundle
import android.util.Log
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.acknowledgePurchase
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import com.ziweiliu.xiaojiudan.core.PlusAccess
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import java.lang.ref.WeakReference

/**
 * The Play Billing Library client for the one Menulet Plus product. Every call connects on demand and the library
 * reconnects by itself; a device without Google Play answers UNAVAILABLE instead of throwing. Call from the main
 * thread: the purchase sheet opens over the activity that is currently resumed.
 */
class GooglePlayBilling(application: Application) : PlayBilling {
    private val _updates = MutableSharedFlow<PurchaseUpdate>(extraBufferCapacity = 8)
    override val updates: SharedFlow<PurchaseUpdate> = _updates.asSharedFlow()
    private val client = BillingClient.newBuilder(application)
        .setListener { result, purchases -> _updates.tryEmit(PurchaseUpdate(billingCode(result.responseCode), purchases.orEmpty().map(::playPurchase))) }
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .build()
    private val connection = Mutex()
    private var setup: CompletableDeferred<BillingCode>? = null
    private var details: ProductDetails? = null
    private var resumed = WeakReference<Activity>(null)

    init {
        application.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
            override fun onActivityResumed(activity: Activity) { resumed = WeakReference(activity) }
            override fun onActivityPaused(activity: Activity) { if (resumed.get() === activity) resumed = WeakReference(null) }
            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) {}
            override fun onActivityStarted(activity: Activity) {}
            override fun onActivityStopped(activity: Activity) {}
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) {}
            override fun onActivityDestroyed(activity: Activity) {}
        })
    }

    override suspend fun product(): Pair<BillingCode, PlayProduct?> = guarded(BillingCode.ERROR to null) {
        connect().takeIf { it != BillingCode.OK }?.let { return@guarded it to null }
        val product = QueryProductDetailsParams.Product.newBuilder().setProductId(PlusAccess.PRODUCT_ID).setProductType(BillingClient.ProductType.INAPP).build()
        val result = client.queryProductDetails(QueryProductDetailsParams.newBuilder().setProductList(listOf(product)).build())
        val found = result.productDetailsList.orEmpty().firstOrNull { it.productId == PlusAccess.PRODUCT_ID && offer(it) != null }
        details = found
        billingCode(result.billingResult.responseCode) to found?.let { PlayProduct(offer(it)!!.formattedPrice) }
    }

    override suspend fun purchases(): Pair<BillingCode, List<PlayPurchase>> = guarded(BillingCode.ERROR to emptyList()) {
        connect().takeIf { it != BillingCode.OK }?.let { return@guarded it to emptyList() }
        val result = client.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build())
        billingCode(result.billingResult.responseCode) to result.purchasesList.map(::playPurchase)
    }

    override suspend fun acknowledge(token: String): BillingCode = guarded(BillingCode.ERROR) {
        connect().takeIf { it != BillingCode.OK }?.let { return@guarded it }
        billingCode(client.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build()).responseCode)
    }

    override suspend fun launchPurchase(): BillingCode = guarded(BillingCode.ERROR) {
        val product = details ?: run { product(); details } ?: return@guarded BillingCode.UNAVAILABLE
        val activity = resumed.get()?.takeUnless { it.isFinishing } ?: return@guarded BillingCode.ERROR
        connect().takeIf { it != BillingCode.OK }?.let { return@guarded it }
        val item = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(product)
            .apply { offer(product)?.offerToken?.let(::setOfferToken) }.build()
        billingCode(client.launchBillingFlow(activity, BillingFlowParams.newBuilder().setProductDetailsParamsList(listOf(item)).build()).responseCode)
    }

    /**
     * One setup at a time: a caller that times out leaves the attempt running, and the next caller waits for that same
     * attempt, because calling startConnection while the client is still connecting is a developer error.
     */
    private suspend fun connect(): BillingCode {
        val attempt = connection.withLock {
            when {
                client.isReady -> return BillingCode.OK
                setup?.isActive == true -> setup!!
                // The library is already re-establishing a dropped connection; calls made now wait for it.
                client.connectionState == BillingClient.ConnectionState.CONNECTING -> return BillingCode.OK
                else -> CompletableDeferred<BillingCode>().also { attempt ->
                    setup = attempt
                    client.startConnection(object : BillingClientStateListener {
                        override fun onBillingSetupFinished(result: BillingResult) { attempt.complete(billingCode(result.responseCode)) }
                        override fun onBillingServiceDisconnected() { attempt.complete(BillingCode.NETWORK) }
                    })
                }
            }
        }
        return withTimeoutOrNull(CONNECT_TIMEOUT_MS) { attempt.await() } ?: BillingCode.NETWORK
    }

    /** Billing must never take the app down: an unexpected library failure is just an unavailable store. */
    private suspend fun <T> guarded(fallback: T, block: suspend () -> T): T =
        try { block() }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (error: Exception) { Log.w("MenuletBilling", "Google Play Billing call failed", error); fallback }

    private companion object {
        const val CONNECT_TIMEOUT_MS = 15_000L
        /** A one-time product's base offer; Play may list it only in the offer list. */
        fun offer(details: ProductDetails) = details.oneTimePurchaseOfferDetails ?: details.oneTimePurchaseOfferDetailsList?.firstOrNull()
        fun playPurchase(purchase: Purchase) = PlayPurchase(purchase.products, when (purchase.purchaseState) {
            Purchase.PurchaseState.PURCHASED -> PurchaseState.PURCHASED
            Purchase.PurchaseState.PENDING -> PurchaseState.PENDING
            else -> PurchaseState.UNSPECIFIED
        }, purchase.purchaseToken, purchase.isAcknowledged)
    }
}

internal fun billingCode(responseCode: Int): BillingCode = when (responseCode) {
    BillingResponseCode.OK -> BillingCode.OK
    BillingResponseCode.USER_CANCELED -> BillingCode.CANCELED
    BillingResponseCode.ITEM_ALREADY_OWNED -> BillingCode.ALREADY_OWNED
    BillingResponseCode.BILLING_UNAVAILABLE, BillingResponseCode.FEATURE_NOT_SUPPORTED, BillingResponseCode.ITEM_UNAVAILABLE -> BillingCode.UNAVAILABLE
    BillingResponseCode.SERVICE_UNAVAILABLE, BillingResponseCode.SERVICE_DISCONNECTED, BillingResponseCode.SERVICE_TIMEOUT,
    BillingResponseCode.NETWORK_ERROR -> BillingCode.NETWORK
    else -> BillingCode.ERROR
}
