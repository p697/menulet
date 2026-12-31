package com.ziweiliu.xiaojiudan.data

import kotlinx.serialization.json.*
import java.time.Instant
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction

enum class BackupFailure { INVALID, UNSUPPORTED, TOO_LARGE, MISSING_PHOTO }
class BackupException(val reason: BackupFailure, cause: Throwable? = null) :
    Exception("Backup ${reason.name.lowercase()}", cause)

internal fun ensureBackup(value: Boolean, reason: BackupFailure = BackupFailure.INVALID) {
    if (!value) throw BackupException(reason)
}

object BackupValidation {
    const val MAX_BYTES = 256L * 1024 * 1024
    const val MAX_JSON_BYTES = 16L * 1024 * 1024
    const val MAX_PHOTO_BYTES = 16L * 1024 * 1024
    private val uuid = Regex("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")
    val defaultMenuIDs = setOf("DC27A301-6373-4E04-983D-38A8A0B2D101", "DC27A301-6373-4E04-983D-38A8A0B2D102", "DC27A301-6373-4E04-983D-38A8A0B2D103")

    fun isUUID(value: String) = uuid.matches(value)
    fun safePath(path: String): Boolean {
        if (path.isEmpty() || path.startsWith('/') || path.any { it == '\\' || it == ':' || it == '\u0000' }) return false
        val parts = path.split('/')
        return parts.withIndex().all { (i, part) -> part != "." && part != ".." && (part.isNotEmpty() || i == parts.lastIndex) }
    }

    fun decode(bytes: ByteArray): BackupArchive {
        ensureBackup(bytes.size <= MAX_JSON_BYTES, BackupFailure.TOO_LARGE)
        // Bound nesting before the recursive JSON parser sees untrusted input.
        var depth = 0; var quoted = false; var escaped = false
        for (byte in bytes) {
            val c = byte.toInt().toChar()
            if (quoted) { if (escaped) escaped = false else if (c == '\\') escaped = true else if (c == '"') quoted = false }
            else when (c) { '"' -> quoted = true; '{', '[' -> { depth++; ensureBackup(depth <= 128) }; '}', ']' -> depth-- }
            ensureBackup(depth >= 0)
        }
        ensureBackup(depth == 0 && !quoted)
        try {
            val text = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).decode(ByteBuffer.wrap(bytes)).toString()
            val root = StorageJson.format.parseToJsonElement(text).jsonObject
            ensureBackup(root["schemaVersion"]?.jsonPrimitive?.intOrNull == 1, BackupFailure.UNSUPPORTED)
            // Required iOS arrays and metadata must not be fabricated by Kotlin defaults.
            ensureBackup(listOf("exportedAt", "app", "cabinet", "customIngredients", "shoppingList", "favorites", "personalRecipes", "preferredVersions", "journal").all { root.containsKey(it) })
            return StorageJson.format.decodeFromJsonElement<BackupArchive>(root).also(::validate)
        } catch (error: BackupException) { throw error }
        catch (error: Exception) { throw BackupException(BackupFailure.INVALID, error) }
    }

    fun validate(archive: BackupArchive) {
        ensureBackup(archive.schemaVersion == 1, BackupFailure.UNSUPPORTED)
        date(archive.exportedAt)
        val state = archive.toState()
        ensureBackup(state.cabinet.size + state.customIngredients.size + state.shoppingList.size + state.favorites.size +
            state.personalRecipes.size + state.preferredVersions.size + state.journal.size + state.drinkMenus.size + state.pours.size <= 20_000, BackupFailure.TOO_LARGE)
        unique(state.customIngredients.map { it.id }); unique(state.shoppingList.map { it.ingredient }); unique(state.favorites.map { it.recipe })
        unique(state.personalRecipes.map { it.id }); unique(state.preferredVersions.map { it.cocktail }); unique(state.journal.map { it.id.uppercase() })
        state.cabinet.forEach { id(it.ingredient); text(it.brand, 1_000); date(it.addedAt) }
        state.customIngredients.forEach {
            id(it.id); ensureBackup(it.id.startsWith("custom_")); ensureBackup(it.name.isNotBlank()); text(it.name, 1_000)
            ensureBackup(it.kind in setOf("spirit", "liqueur", "wine", "bitters", "soda", "juice", "syrup", "dairy", "fruit", "herb", "pantry", "tea"))
            it.parent?.let(::id); ensureBackup(it.parent != it.id); abv(it.abv); date(it.createdAt)
        }
        parents(state.customIngredients.mapNotNull { row -> row.parent?.let { row.id to it } }.toMap())
        state.shoppingList.forEach { id(it.ingredient); text(it.reason, 20_000); text(it.storedReason, 20_000); date(it.addedAt) }
        state.favorites.forEach { id(it.recipe); date(it.addedAt) }
        state.preferredVersions.forEach { id(it.cocktail); id(it.recipe); date(it.modifiedAt) }
        state.personalRecipes.forEach { id(it.id); ensureBackup(it.id.startsWith("personal_")); ensureBackup(it.recipe.string("id") == it.id); recipe(it.recipe); date(it.modifiedAt) }
        state.journal.forEach {
            ensureBackup(isUUID(it.id)); it.recipe?.let(::id); text(it.title, 2_000); text(it.note, 100_000)
            ensureBackup(it.rating in 0..5); date(it.date)
            ensureBackup(it.tags.size <= 100 && (it.storedTags?.size ?: 0) <= 100)
            (it.tags + (it.storedTags ?: emptyList())).forEach { tag -> text(tag, 2_000) }
            it.photo?.let { path -> ensureBackup(path == "photos/${it.id}.jpg") }
            it.photoRevision?.let { revision -> ensureBackup(it.photo != null && isUUID(revision)) }
            it.recipeSnapshot?.let { value -> snapshot(value, 200) }
        }
        // A day this version cannot read is left out when merging, as on iOS; it is no reason to refuse the rest.
        state.pours.forEach {
            text(it.day, 16); id(it.recipe); text(it.title, 2_000); date(it.pouredAt)
            ensureBackup(it.colors.size <= 8); it.colors.forEach { color -> text(color, 16) }
        }
        unique(state.drinkMenus.map { it.string("id").uppercase() })
        state.drinkMenus.forEach(::menu)
        unique(state.deletedDefaultMenuIDs.map(String::uppercase))
        ensureBackup(state.deletedDefaultMenuIDs.all { it.uppercase() in defaultMenuIDs })
        ensureBackup(state.drinkMenus.none { menu -> state.deletedDefaultMenuIDs.any { it.equals(menu.string("id"), true) } })
    }

    fun parents(parents: Map<String, String>) {
        for (start in parents.keys) {
            val visited = mutableSetOf<String>(); var next: String? = start
            while (next != null) { ensureBackup(visited.add(next) && visited.size <= 32); next = parents[next] }
        }
    }

    /** Catalog overlays include bundled ancestors, which must count toward cycle/depth checks. */
    fun validateIngredientGraphs(state: AppState, bundledParents: Map<String, String>) {
        val current = bundledParents.toMutableMap()
        state.customIngredients.forEach { row ->
            current.remove(row.id)
            row.parent?.let { current[row.id] = it }
        }
        parents(current)
        fun overlay(values: JsonArray, base: Map<String, String>): Map<String, String> {
            val result = base.toMutableMap()
            values.forEach { value ->
                val item = value.jsonObject
                val id = item.string("id")
                result.remove(id)
                item.optionalString("parent")?.let { result[id] = it }
            }
            parents(result)
            return result
        }
        fun snapshotGraphs(value: JsonObject, base: Map<String, String>) {
            val captured = overlay(value.array("ingredients"), base)
            (value["baseline"] as? JsonObject)?.let { overlay(it.array("ingredients"), captured) }
        }
        state.journal.forEach { it.recipeSnapshot?.let { snapshot -> snapshotGraphs(snapshot, current) } }
        state.drinkMenus.forEach { menu ->
            val captured = overlay(menu.array("ingredients"), current)
            menu.array("drinks").forEach { snapshotGraphs(it.jsonObject["snapshot"]!!.jsonObject, captured) }
        }
    }

    fun menu(value: JsonObject) {
        ensureBackup(isUUID(value.string("id")))
        ensureBackup(value.string("title").codePointCount(0, value.string("title").length) <= 120)
        ensureBackup((value.optionalString("subtitle") ?: "").length <= 1_000)
        date(value.string("createdAt")); date(value.string("modifiedAt")); value.optionalString("date")?.let(::date)
        val guests = value.array("guests"); ensureBackup(guests.size <= 200)
        guests.forEach { guest -> ensureBackup((guest as? JsonPrimitive)?.isString == true); text(guest.jsonPrimitive.content, 2_000) }
        val drinks = value.array("drinks"); ensureBackup(drinks.size <= 100)
        unique(drinks.map { it.jsonObject.string("id").uppercase() })
        val recipes = mutableListOf<String>()
        drinks.forEach {
            val drink = it.jsonObject; ensureBackup(isUUID(drink.string("id")))
            val captured = drink["snapshot"]!!.jsonObject; snapshot(captured, 1_000)
            recipes += captured["recipe"]!!.jsonObject.string("id")
        }
        unique(recipes); ingredients(value.array("ingredients"), 1_000)
        (value["design"] as? JsonObject)?.let { design ->
            numberRange(design, "textScale", .9, 1.2); numberRange(design, "spacing", .8, 1.3)
            design["pageCount"]?.takeUnless { it is JsonNull }?.let { ensureBackup(it.jsonPrimitive.intOrNull in 1..100) }
            text(design.optionalString("caption"), 800)
            (design["text"] as? JsonObject)?.let { copies ->
                ensureBackup(copies.size <= 100)
                copies.values.forEach { copy -> text(copy.jsonObject.optionalString("name"), 480); text(copy.jsonObject.optionalString("note"), 2_000) }
            }
            val stickers = design.array("stickers"); ensureBackup(stickers.size <= 400)
            unique(stickers.map { it.jsonObject.string("id").uppercase() })
            stickers.forEach { item ->
                val sticker = item.jsonObject; ensureBackup(isUUID(sticker.string("id"))); text(sticker.string("asset"), 320)
                ensureBackup(sticker["page"]?.jsonPrimitive?.intOrNull in 0..99)
                numberRange(sticker, "x", 0.0, 1.0, true); numberRange(sticker, "y", 0.0, 1.0, true)
                numberRange(sticker, "size", .08, .5, true); numberRange(sticker, "rotation", -180.0, 180.0, true)
            }
        }
    }

    private fun recipe(value: JsonObject) {
        id(value.string("id")); val name = value.string("name"); ensureBackup(name.isNotBlank()); text(name, 2_000)
        val items = value.array("items"); val steps = value.array("steps")
        ensureBackup(items.size in 1..100 && steps.size in 1..100)
        items.forEach { item -> id(item.jsonObject.string("ingredient")); numberRange(item.jsonObject["amount"]!!.jsonObject, "value", Double.MIN_VALUE, 1_000_000.0, true) }
        steps.forEach { text(it.jsonPrimitive.content, 20_000) }
    }
    private fun snapshot(value: JsonObject, maximumIngredients: Int) {
        recipe(value["recipe"]!!.jsonObject)
        val servings = value["servings"]?.jsonPrimitive?.intOrNull ?: 1; ensureBackup(servings in 1..1_000)
        ingredients(value.array("ingredients"), maximumIngredients)
        (value["baseline"] as? JsonObject)?.let { recipe(it["recipe"]!!.jsonObject); ingredients(it.array("ingredients"), 1_000) }
    }
    private fun ingredients(values: JsonArray, maximum: Int) {
        ensureBackup(values.size <= maximum); unique(values.map { it.jsonObject.string("id") })
        values.forEach { id(it.jsonObject.string("id")); abv(it.jsonObject["abv"]?.takeUnless { it is JsonNull }?.jsonPrimitive?.doubleOrNull) }
        parents(values.mapNotNull { row -> row.jsonObject.optionalString("parent")?.let { row.jsonObject.string("id") to it } }.toMap())
    }
    private fun numberRange(value: JsonObject, key: String, min: Double, max: Double, required: Boolean = false) {
        val node = value[key]; if (!required && (node == null || node is JsonNull)) return
        val number = (node as? JsonPrimitive)?.doubleOrNull
        ensureBackup(number != null && number.isFinite() && number in min..max)
    }
    private fun abv(value: Double?) { ensureBackup(value == null || value.isFinite() && value in 0.0..1.0) }
    private fun id(value: String) { ensureBackup(value.isNotEmpty() && value.toByteArray().size <= 256 && '\u0000' !in value) }
    private fun text(value: String?, maxBytes: Int) { ensureBackup((value?.toByteArray()?.size ?: 0) <= maxBytes) }
    private fun date(value: String) { try { Instant.parse(value) } catch (e: Exception) { throw BackupException(BackupFailure.INVALID, e) } }
    private fun unique(values: List<String>) { ensureBackup(values.toSet().size == values.size) }
}

internal fun JsonObject.string(key: String): String = (get(key) as? JsonPrimitive)?.takeIf { it.isString }?.content ?: throw BackupException(BackupFailure.INVALID)
internal fun JsonObject.optionalString(key: String): String? = get(key)?.takeUnless { it is JsonNull }?.let { (it as? JsonPrimitive)?.takeIf { value -> value.isString }?.content ?: throw BackupException(BackupFailure.INVALID) }
internal fun JsonObject.array(key: String): JsonArray = get(key)?.takeUnless { it is JsonNull }?.let { it as? JsonArray ?: throw BackupException(BackupFailure.INVALID) } ?: JsonArray(emptyList())
