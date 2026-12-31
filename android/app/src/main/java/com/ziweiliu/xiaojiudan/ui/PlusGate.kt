package com.ziweiliu.xiaojiudan.ui

import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import com.ziweiliu.xiaojiudan.billing.PlusStore
import com.ziweiliu.xiaojiudan.core.*
import kotlinx.coroutines.launch

/** One thing waiting on Plus. It goes on by itself once Plus is bought, and is forgotten when the page closes without it. */
@Stable internal class PlusGate<T : Any>(private val plus: PlusStore, wanted: MutableState<T?>) {
    var wanted: T? by wanted
        private set
    private var asking = false

    suspend fun ask(free: Boolean, wish: T, go: (T) -> Unit) {
        if (free || plus.hasPlus) return go(wish)
        if (asking || wanted != null) return
        asking = true
        // Right after launch Play may not have answered yet: an owner never sees the page because of that.
        val owned = try { plus.entitlement() } finally { asking = false }
        if (owned) go(wish) else wanted = wish
    }

    /** The page has closed. That may be reported twice, and the second time there is nothing left to go on with. */
    fun settle(go: (T) -> Unit) {
        val held = wanted ?: return
        wanted = null
        if (plus.hasPlus) go(held)
    }
}

/**
 * iOS `plusSheet`: stands before `go` where a menu leaves the app. Call the answer with what is wanted. The wish outlives
 * the activity, which Play's own page may take down. Without a store nothing is asked.
 */
@Composable internal fun <T : Any> rememberPlusGate(plus: PlusStore?, menu: DrinkMenu, catalog: Catalog, programs: Map<String, PreparationProgram>,
    sold: List<MenuPosterStyle> = PlusAccess.paintings, go: (T) -> Unit): (T) -> Unit {
    if (plus == null) return go
    val scope = rememberCoroutineScope()
    val waiting = rememberSaveable { mutableStateOf<T?>(null) }
    val gate = remember(plus, waiting) { PlusGate(plus, waiting) }
    val next by rememberUpdatedState(go)
    if (gate.wanted != null) PlusPaywallSheet(plus, catalog, menu, programs, sold) { gate.settle { next(it) } }
    return { wish -> scope.launch { gate.ask(PlusAccess.canHandOut(menu, plus.hasPlus, sold), wish) { next(it) } } }
}
