package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.json.*
import java.util.Base64

/** The iOS schema-1 String format: values survive unit/language changes and archive round trips. */
sealed interface ShoppingReason {
    data object RunningLow : ShoppingReason
    data class Drink(val id: String, val fallbackName: String)
    data class Recipes(val drinks: List<Drink>, val total: Int) : ShoppingReason
    data class Party(val amounts: List<PartyAmount>) : ShoppingReason
    data class Custom(val value: String) : ShoppingReason
    sealed interface PartyAmount {
        data class Ingredient(val amount: Amount) : PartyAmount
        data class Grams(val value: Double) : PartyAmount
        data class Ice(val kilograms: Double, val pounds: Int) : PartyAmount
        fun text(words: L10n, pounds: Boolean = false): String = words.tr("约 {0}", when (this) {
            is Ingredient -> Serving.text(amount, ounces = words.ounces, l10n = words)
            is Grams -> "${Serving.number(value, words)} g"
            is Ice -> if (pounds) "${Serving.number(this.pounds.toDouble(), words)} lb" else "${Serving.number(kilograms, words)} kg"
        })
    }

    fun text(words: L10n, catalog: Catalog? = null, pounds: Boolean = false): String = when (this) {
        RunningLow -> words.tr("快用完了")
        is Recipes -> {
            val names = drinks.joinToString(words.listSeparator) { drink -> catalog?.recipe(drink.id)?.let(words::recipeName) ?: words.tr(drink.fallbackName) }
            if (total > drinks.size) words.tr("为了{0}等 {1} 杯", names, total) else words.tr("为了{0}", names)
        }
        is Party -> words.tr("朋友要来") + " · " + amounts.joinToString(words.listSeparator) { it.text(words, pounds) }
        is Custom -> value
    }

    val stored: String get() {
        val value = when (this) {
            RunningLow -> buildJsonObject { put("runningLow", buildJsonObject {}) }
            is Custom -> associated("custom", JsonPrimitive(value))
            is Recipes -> buildJsonObject { put("recipes", buildJsonObject {
                put("_0", JsonArray(drinks.map { buildJsonObject { put("id", it.id); put("fallbackName", it.fallbackName) } })); put("total", total)
            }) }
            is Party -> associated("party", JsonArray(amounts.map { amount -> when (amount) {
                is PartyAmount.Ingredient -> associated("ingredient", buildJsonObject { put("value", amount.amount.value); put("unit", amount.amount.unit.name) })
                is PartyAmount.Grams -> associated("grams", JsonPrimitive(amount.value))
                is PartyAmount.Ice -> buildJsonObject { put("ice", buildJsonObject { put("kilograms", amount.kilograms); put("pounds", amount.pounds) }) }
            } }))
        }
        return prefix + Base64.getEncoder().encodeToString(value.toString().toByteArray(Charsets.UTF_8))
    }

    companion object {
        private const val prefix = "menulet:reason:v1:"
        private fun associated(key: String, value: JsonElement) = buildJsonObject { put(key, buildJsonObject { put("_0", value) }) }
        fun forRecipes(recipes: List<Recipe>): ShoppingReason = Recipes(recipes.take(2).map { Drink(it.id, it.name) }, recipes.size)
        fun forParty(line: PartyPrep.Line): PartyAmount = line.grams?.let { PartyAmount.Grams(it) } ?: PartyAmount.Ingredient(line.amount)
        fun decode(value: String): ShoppingReason {
            if (!value.startsWith(prefix)) return if (value == "快用完了") RunningLow else Custom(value)
            return runCatching {
                require(value.length <= 30_000)
                val root = Json.parseToJsonElement(String(Base64.getDecoder().decode(value.removePrefix(prefix)), Charsets.UTF_8)).jsonObject
                require(root.size == 1)
                val (key, raw) = root.entries.single(); val body = raw.jsonObject
                when (key) {
                    "runningLow" -> RunningLow
                    "custom" -> Custom(body.getValue("_0").jsonPrimitive.content)
                    "recipes" -> {
                        val drinks = body.getValue("_0").jsonArray.map { item -> item.jsonObject.let { Drink(it.getValue("id").jsonPrimitive.content, it.getValue("fallbackName").jsonPrimitive.content) } }
                        val total = body.getValue("total").jsonPrimitive.int
                        require(drinks.size in 1..2 && total >= drinks.size && drinks.all { it.id.isNotBlank() && it.fallbackName.isNotBlank() })
                        Recipes(drinks, total)
                    }
                    "party" -> {
                        val amounts = body.getValue("_0").jsonArray.map { item ->
                            require(item.jsonObject.size == 1)
                            val (type, element) = item.jsonObject.entries.single(); val payload = element.jsonObject
                            fun number(name: String) = payload.getValue(name).jsonPrimitive.double.also { require(it.isFinite() && it >= 0) }
                            when (type) {
                                "ingredient" -> payload.getValue("_0").jsonObject.let { amount -> PartyAmount.Ingredient(Amount(amount.getValue("value").jsonPrimitive.double.also { require(it.isFinite() && it >= 0) }, AmountUnit.valueOf(amount.getValue("unit").jsonPrimitive.content))) }
                                "grams" -> PartyAmount.Grams(number("_0"))
                                "ice" -> PartyAmount.Ice(number("kilograms"), payload.getValue("pounds").jsonPrimitive.int.also { require(it >= 0) })
                                else -> error("Unknown party amount")
                            }
                        }
                        require(amounts.isNotEmpty()); Party(amounts)
                    }
                    else -> error("Unknown reason")
                }
            }.getOrElse { Custom(value) }
        }
    }
}
