package com.ziweiliu.xiaojiudan.ui

import com.ziweiliu.xiaojiudan.core.*
import com.ziweiliu.xiaojiudan.data.*
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import java.time.Instant
import java.time.ZoneId

/** How an evening starts and where it goes when it is over (iOS `PartyContainer`). What happens in between is `PartyNight`. */
internal object Evening {
    /** Every drink there is, the ones without alcohol too: somebody at the table will want one. */
    fun menu(state: AppState, catalog: Catalog): List<DrinkSummary> = MenuBuilder(catalog).menu(Pantry(state.cabinetIngredientIDs),
        preferred = state.preferredVersions.associate { it.cocktail to it.recipe }, includesNonAlcoholic = true).all

    /** An empty menu for tonight, to be filled by hand. */
    fun blank(words: L10n): PartyNight {
        val title = words.tr("今晚")
        return PartyNight(DrinkMenu.create(title).copy(subtitle = if (words.showsEnglishEcho("Tonight", title)) "Tonight" else "").withPosterStyle(MenuPosterStyle.window))
    }

    /** Tonight's menu picked from what is at home, on a page that can still be changed. Null when that is too little for one. */
    fun picked(all: List<DrinkSummary>, catalog: Catalog, words: L10n, seed: Long): PartyNight? =
        PartyPick.drinks(catalog, all, seed = seed).takeIf { it.size >= PartyPick.FEWEST }?.let { blank(words).filled(it, catalog) }

    /** As many other drinks from the same shelf. */
    fun shuffled(night: PartyNight, all: List<DrinkSummary>, catalog: Catalog, seed: Long): PartyNight =
        PartyPick.drinks(catalog, all, maxOf(PartyPick.FEWEST, night.menu.drinks.size), seed).takeIf { it.size >= PartyPick.FEWEST }?.let { night.filled(it, catalog) } ?: night

    /** A menu for tonight: the one it was written for, or a fresh copy of one that has already had its evening. */
    fun from(raw: JsonObject, words: L10n): PartyNight {
        val document = MenuDocument.decode(raw)
        val shown = displayedMenu(document.menu.onDisplay(), raw, words)
        val menu = if (document.menu.guests != null || document.menu.isUneditedStarter) document.withMenu(shown).duplicate(l10n = words).menu else shown
        return PartyNight(menu.copy(title = shown.title, date = null), PartyNight.Stage.ordering)
    }
}

/** The name of a bottle on the shelf. Another brand of the same thing is another bottle. */
internal val CabinetItem.bottle: String get() = if (brand == null) ingredient else "$ingredient/$brand"

/** A bottle that was poured from tonight. `label` is its brand where two of a kind stand side by side. */
internal data class EveningBottle(val id: String, val ingredient: Ingredient, val label: String)

/** The bottles on the shelf that went into what was served, in the order they were first needed. */
internal fun AppState.bottlesOpened(night: PartyNight, catalog: Catalog, words: L10n): List<EveningBottle> {
    val matcher = Matcher(night.menu.catalog(catalog))
    val index = matcher.index(Pantry(cabinetIngredientIDs))
    return night.served(catalog, words).flatMap { matcher.match(it.drink.snapshot.recipe, index).lines }.mapNotNull { line ->
        when (val status = line.status) {
            is LineStatus.Have -> status.owned
            is LineStatus.Substitute -> status.owned
            is LineStatus.Uncertain -> status.owned
            LineStatus.Missing, LineStatus.OptionalMissing -> null
        }
    }.distinct().mapNotNull { matcher.catalog[it] }.filter { it.kind in drinkable }.flatMap { ingredient ->
        val bottles = cabinet.filter { it.ingredient == ingredient.id }.distinctBy { it.bottle }
        bottles.map { EveningBottle(it.bottle, ingredient, it.brand?.takeIf { bottles.size > 1 } ?: words.ingredientName(ingredient)) }
    }
}
private val drinkable = setOf(IngredientKind.spirit, IngredientKind.liqueur, IngredientKind.bitters, IngredientKind.wine)

/**
 * Closes the evening in its one safe order: first the menu, what was served and the shelf are written, all or nothing, and
 * only then is the evening let go. One that could not be kept is still under way.
 */
internal suspend fun LocalNotes.putAway(night: PartyNight, emptied: Set<String>, catalog: Catalog, words: L10n, write: suspend ((AppState) -> AppState) -> Unit) {
    write { it.puttingAway(night, emptied, catalog, words) }
    if (this.night.value?.menu?.id == night.menu.id) setNight(null)
}

/** The app was stopped between the two: this evening is kept already. A menu that had its evening is never taken out for another. */
internal fun AppState.hasPutAway(night: PartyNight): Boolean =
    drinkMenus.any { menuId(it).equals(night.menu.id, true) && it["guests"] is JsonArray }

/**
 * Puts the evening away in one write: the menu joins the others, each drink served joins the month, and the bottles that
 * ran out, named by `CabinetItem.bottle`, leave the shelf. Doing it twice changes nothing more, so an interrupted one can simply be done again.
 */
internal fun AppState.puttingAway(night: PartyNight, emptied: Set<String>, catalog: Catalog, words: L10n,
    now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): AppState {
    val id = night.menu.id
    val names = night.guests
    // Written over the menu it came from, so fields this version does not know stay with it.
    val document = drinkMenus.firstOrNull { menuId(it).equals(id, true) }?.let(MenuDocument::decode) ?: MenuDocument.create(night.menu)
    val saved = document.withMenu(night.menu.copy(date = JsonPrimitive(now.seconds()), guests = names, modifiedAt = JsonPrimitive(now.seconds()))).encode()
    BackupValidation.menu(saved)
    val note = if (names.isEmpty()) "" else words.tr("和{0}", names.joinToString(words.listSeparator))
    val known = night.menu.catalog(catalog)
    val written = night.served(catalog, words).fold(this) { state, round ->
        state.serving(round.drink.snapshot.recipe, round.name, known, round.count, note, now, zone)
    }
    return written.copy(
        drinkMenus = drinkMenus.filterNot { menuId(it).equals(id, true) } + saved,
        deletedDefaultMenuIDs = deletedDefaultMenuIDs.filterNot { it.equals(id, true) },
        cabinet = cabinet.filterNot { it.bottle in emptied },
    )
}
