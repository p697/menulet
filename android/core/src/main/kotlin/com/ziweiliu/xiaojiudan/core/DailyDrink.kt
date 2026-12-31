package com.ziweiliu.xiaojiudan.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.SerializationException
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/** A day of the reader's own calendar, wherever they are when they pour. "2026-12-30", as iOS `Day`. */
@Serializable(with = Day.KeySerializer::class)
data class Day(val year: Int, val month: Int, val day: Int) : Comparable<Day> {
    val key: String get() = String.format(Locale.ROOT, "%04d-%02d-%02d", year, month, day)
    /** Counted from the first of its month: an imported "2026-02-31" runs on into March, as it does on iOS. */
    val date: LocalDate get() = LocalDate.of(year, month, 1).plusDays(day - 1L)
    /** Counts on by one a day. */
    val number: Int get() = MenuBuilder.dayNumber(date).toInt()
    /** 1 is Sunday. */
    val weekday: Int get() = date.dayOfWeek.value % 7 + 1
    /** Every day of its month. */
    val wholeMonth: List<Day> get() = (1..date.lengthOfMonth()).map { copy(day = it) }
    fun adding(days: Int): Day = of(date.plusDays(days.toLong()))
    /** Noon, so no change of clocks moves it to another day. */
    fun noon(zone: ZoneId = ZoneId.systemDefault()): Instant = date.atTime(12, 0).atZone(zone).toInstant()
    override fun compareTo(other: Day): Int = compareValuesBy(this, other, Day::year, Day::month, Day::day)

    companion object {
        fun of(date: LocalDate): Day = Day(date.year, date.monthValue, date.dayOfMonth)
        fun of(instant: Instant, zone: ZoneId = ZoneId.systemDefault()): Day = of(instant.atZone(zone).toLocalDate())
        fun today(zone: ZoneId = ZoneId.systemDefault()): Day = of(LocalDate.now(zone))
        /** Keys come from backups too, so a year no calendar here can hold is not a day. */
        fun parse(key: String): Day? {
            val parts = key.split('-').mapNotNull(String::toIntOrNull)
            if (parts.size != 3 || parts[0] !in 1..9999 || parts[1] !in 1..12 || parts[2] !in 1..31) return null
            return Day(parts[0], parts[1], parts[2])
        }
    }

    object KeySerializer : KSerializer<Day> {
        override val descriptor = PrimitiveSerialDescriptor("Day", PrimitiveKind.STRING)
        override fun serialize(encoder: Encoder, value: Day) = encoder.encodeString(value.key)
        override fun deserialize(decoder: Decoder): Day = parse(decoder.decodeString()) ?: throw SerializationException("Not a day")
    }
}

/** Why a drink is the one for its day. Each is something the app knows, never a guess about the reader or the weather. */
@Serializable
sealed interface DailyReason {
    @Serializable @SerialName("yearEnd") data object YearEnd : DailyReason
    @Serializable @SerialName("newYear") data object NewYear : DailyReason
    @Serializable @SerialName("christmas") data object Christmas : DailyReason
    @Serializable @SerialName("friday") data object Friday : DailyReason
    @Serializable @SerialName("weekend") data object Weekend : DailyReason
    @Serializable @SerialName("monday") data object Monday : DailyReason
    @Serializable @SerialName("summer") data object Summer : DailyReason
    @Serializable @SerialName("winterHot") data object WinterHot : DailyReason
    @Serializable @SerialName("winter") data object Winter : DailyReason
    /** Everything for it is at home, or everything but one. */
    @Serializable @SerialName("atHome") data object AtHome : DailyReason
    @Serializable @SerialName("oneShort") data class OneShort(val ingredient: String) : DailyReason
    /** Last night's was a strong one. */
    @Serializable @SerialName("lighter") data object Lighter : DailyReason
    /** It tastes like a drink the reader kept, named by its recipe. */
    @Serializable @SerialName("like") data class Like(val recipe: String) : DailyReason
    /** Nothing but what it is; the page shows its own line. */
    @Serializable @SerialName("known") data object Known : DailyReason

    fun text(catalog: Catalog, words: L10n): String? = when (this) {
        YearEnd -> words.tr("今年最后一天，来杯有气泡的")
        NewYear -> words.tr("新年第一杯，清爽一点")
        Christmas -> words.tr("圣诞了，来杯暖和的")
        Friday -> words.tr("周五了，来杯热闹的")
        Weekend -> words.tr("周末不赶时间，慢慢调一杯")
        Monday -> words.tr("周一，来杯轻松的")
        Summer -> words.tr("夏天，来杯清爽的")
        WinterHot -> words.tr("冬天，来杯热的")
        Winter -> words.tr("冬天，来杯厚实的")
        AtHome -> words.tr("家里的材料，正好能调这杯")
        is OneShort -> catalog[ingredient]?.let { words.tr("再添一样{0}，就能调了", words.ingredientName(it)) }
        Lighter -> words.tr("昨天喝得烈，今天淡一点")
        is Like -> catalog.recipe(recipe)?.let { words.tr("你喜欢{0}，这杯是一路的", words.recipeName(it)) }
        Known -> null
    }
}

@Serializable
data class DailyPick(val day: Day, val recipe: String, val reason: DailyReason)

/**
 * Chooses the drink of a day, and says why (iOS `DailyDrink`). The same day, cabinet and history always give the same
 * drink, on either platform.
 */
class DailyDrink(
    private val catalog: Catalog,
    /** Every drink that can stand on the first page. */
    drinks: List<DrinkSummary>,
    private val climate: Climate = climate(),
    /** Cocktails poured or drunk of late, left out while there are others. */
    private val recent: Set<String> = emptySet(),
    private val liked: List<Recipe> = emptyList(),
    /** The strength of the last drink the reader had, and when. */
    private val last: Last? = null,
) {
    enum class Climate { north, south, tropics }
    data class Last(val day: Day, val abv: Double)

    private val drinks = drinks.sortedWith(compareBy<DrinkSummary> { catalog.famousRank(it.recipe.cocktailID) }.thenBy { it.recipe.difficulty }.thenBy { it.id })

    /** Today's and the days after it. What was already said for today stands; the rest follow what is known now. */
    fun plan(from: Day, days: Int, keeping: DailyPick? = null): List<DailyPick> {
        val used = recent.toMutableSet()
        return (0 until days).mapNotNull { offset ->
            val next = from.adding(offset)
            val kept = keeping?.takeIf { offset == 0 && it.day == from && catalog.recipe(it.recipe) != null }
            (kept ?: pick(next, used))?.also { pick -> catalog.recipe(pick.recipe)?.let { used += it.cocktailID } }
        }
    }

    private fun pick(day: Day, used: Set<String>): DailyPick? {
        val pool = drinks.filter { it.recipe.cocktailID !in used }.ifEmpty { drinks }
        if (pool.isEmpty()) return null
        for (reason in reasons(day, pool)) {
            val fitting = pool.filter { fits(it, reason) }
            if (fitting.isEmpty()) continue
            // What can be made tonight comes before what only suits the day.
            val ready = fitting.filter { it.canMake }
            val list = (if (ready.size >= 3) ready else fitting).take(20)
            val drink = list[mix(day.number) % list.size]
            return DailyPick(day, drink.id, when (reason) {
                is DailyReason.OneShort -> drink.missing.firstOrNull()?.let { DailyReason.OneShort(it.id) } ?: reason
                is DailyReason.Like -> cousin(drink.recipe)?.let { DailyReason.Like(it.id) } ?: reason
                else -> reason
            })
        }
        return DailyPick(day, pool[mix(day.number) % minOf(40, pool.size)].id, DailyReason.Known)
    }

    /** What there is to say on a day, the most telling first. The everyday ones take turns. */
    private fun reasons(day: Day, pool: List<DrinkSummary>): List<DailyReason> {
        val first = buildList {
            when {
                day.month == 12 && day.day == 31 -> add(DailyReason.YearEnd)
                day.month == 1 && day.day == 1 -> add(DailyReason.NewYear)
                day.month == 12 && day.day in 24..25 -> add(DailyReason.Christmas)
            }
            if (last != null && last.day == day.adding(-1) && last.abv >= 0.24) add(DailyReason.Lighter)
        }
        val turns = buildList {
            when (day.weekday) {
                6 -> add(DailyReason.Friday)
                7, 1 -> add(DailyReason.Weekend)
                2 -> add(DailyReason.Monday)
            }
            val month = (day.month + (if (climate == Climate.south) 6 else 0) - 1) % 12 + 1
            if (climate == Climate.tropics || month in 6..8) add(DailyReason.Summer)
            if (climate != Climate.tropics && (month == 12 || month <= 2)) { add(DailyReason.WinterHot); add(DailyReason.Winter) }
            if (pool.any { it.canMake }) add(DailyReason.AtHome)
            if (pool.any { it.neededCount == 1 && it.missing.size == 1 }) add(DailyReason.OneShort(""))
            if (liked.isNotEmpty()) add(DailyReason.Like(""))
            add(DailyReason.Known)
        }
        val start = day.number % turns.size
        return first + turns.drop(start) + turns.take(start)
    }

    private fun fits(drink: DrinkSummary, reason: DailyReason): Boolean {
        val recipe = drink.recipe
        val hot = recipe.ice == Ice.hot
        return when (reason) {
            DailyReason.YearEnd -> Flavor.fizzy in recipe.flavors && !hot
            DailyReason.NewYear -> Flavor.refreshing in recipe.flavors && !hot
            DailyReason.Christmas -> hot || (Flavor.creamy in recipe.flavors && Occasion.winter in recipe.occasions)
            DailyReason.Friday -> Occasion.party in recipe.occasions
            DailyReason.Weekend -> recipe.difficulty > 1
            DailyReason.Monday -> Flavor.light in recipe.flavors || (drink.strength.isKnown && drink.strength.abv < 0.12)
            DailyReason.Summer -> Occasion.summer in recipe.occasions && Flavor.refreshing in recipe.flavors && !hot
            DailyReason.WinterHot -> hot
            DailyReason.Winter -> Occasion.winter in recipe.occasions && !hot
            DailyReason.AtHome -> drink.canMake
            is DailyReason.OneShort -> drink.missing.size == 1 && drink.neededCount == 1
            DailyReason.Lighter -> !recipe.isNonAlcoholic && drink.strength.isKnown && drink.strength.abv < 0.13
            is DailyReason.Like -> cousin(recipe) != null
            DailyReason.Known -> catalog.famousRank(recipe.cocktailID) != Int.MAX_VALUE
        }
    }

    /** A drink the reader kept that this one tastes like: the same base, or two flavours in common. */
    private fun cousin(recipe: Recipe): Recipe? = liked.firstOrNull { kept ->
        if (kept.cocktailID == recipe.cocktailID) return@firstOrNull false
        val shared = kept.flavors.intersect(recipe.flavors.toSet()).size
        shared >= 3 || (shared >= 2 && kept.base != null && kept.base == recipe.base)
    }

    companion object {
        /** Where summer comes in January, and where it never leaves. The region is the phone's, not the app's language. */
        fun climate(region: String = Locale.getDefault().country): Climate = when (region) {
            "AU", "NZ", "AR", "CL", "UY", "PY", "BO", "ZA", "BR", "NA", "BW", "ZW", "LS", "SZ" -> Climate.south
            "SG", "MY", "ID", "TH", "PH", "VN", "KH", "LA", "MM", "LK", "MV", "BN", "NG", "GH", "KE", "CR", "PA", "DO", "PR", "JM", "CU", "CO", "EC", "VE" -> Climate.tropics
            else -> Climate.north
        }

        /** Neighbouring days land far apart. The product wraps, as Swift's `&*` does. */
        private fun mix(number: Int): Int = ((number.toULong() * 0x9E3779B97F4A7C15uL) shr 33).toInt()
    }
}

/**
 * What one day left behind: the drink that was drunk, else the one that was poured, and on a day left empty by both, one
 * that was served to friends.
 */
data class DayMark(
    val day: Day,
    /** The drink's name when it was kept, for one that is no longer in the catalog. */
    val title: String,
    val recipe: Recipe?,
    /** The colours of what was in the glass, top first. */
    val colors: List<String>,
    val isDrunk: Boolean,
    /** Made for friends at an evening. Nobody said the reader drank it. */
    val isServed: Boolean = false,
) {
    /** What the reader did themselves stands before what an evening served. */
    internal val standing: Int get() = if (isDrunk) 2 else if (isServed) 0 else 1

    companion object {
        /** The one mark each day wears. `marks` come newest first: the last of equals is the one left standing. */
        fun standing(marks: List<DayMark>): Map<Day, DayMark> = buildMap {
            for (mark in marks) if (this[mark.day].let { it == null || mark.standing > it.standing }) put(mark.day, mark)
        }
    }
}
