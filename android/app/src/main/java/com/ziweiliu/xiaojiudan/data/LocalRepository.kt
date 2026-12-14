package com.ziweiliu.xiaojiudan.data

import android.content.Context
import android.graphics.BitmapFactory
import androidx.room.*
import androidx.room.migration.Migration
import androidx.sqlite.db.SupportSQLiteDatabase
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.*
import java.io.File
import java.io.InputStream
import java.io.IOException
import java.io.OutputStream
import java.util.UUID

@Entity(tableName = "state_chunks")
data class StateChunk(@PrimaryKey val position: Int, val payload: String)

@Dao
interface StateDao {
    @Transaction @Query("SELECT * FROM state_chunks ORDER BY position") fun observe(): Flow<List<StateChunk>>
    @Transaction @Query("SELECT * FROM state_chunks ORDER BY position") suspend fun read(): List<StateChunk>
    @Query("DELETE FROM state_chunks") suspend fun clear()
    @Insert suspend fun insert(chunks: List<StateChunk>)
    @Transaction suspend fun replace(chunks: List<StateChunk>) { clear(); insert(chunks) }
}

@Database(entities = [StateChunk::class], version = 2, exportSchema = true)
abstract class MenuletDatabase : RoomDatabase() {
    abstract fun stateDao(): StateDao
    companion object {
        @Volatile private var instance: MenuletDatabase? = null
        fun get(context: Context): MenuletDatabase = instance ?: synchronized(this) {
            instance ?: create(context, "menulet.db").also { instance = it }
        }
        internal fun create(context: Context, name: String): MenuletDatabase =
            Room.databaseBuilder(context.applicationContext, MenuletDatabase::class.java, name)
                .addMigrations(MIGRATION_1_2).build()

        internal val MIGRATION_1_2 = object : Migration(1, 2) {
            override fun migrate(db: SupportSQLiteDatabase) {
                db.execSQL("CREATE TABLE IF NOT EXISTS state_chunks (position INTEGER NOT NULL, payload TEXT NOT NULL, PRIMARY KEY(position))")
                // Only read the integer length through a CursorWindow. SQLite slices the old large
                // row internally; no migration query ever materializes its complete payload.
                db.query("SELECT length(payload) FROM app_state WHERE id = 1").use { cursor ->
                    if (cursor.moveToFirst()) {
                        val length = cursor.getLong(0)
                        var offset = 0L
                        var position = 0
                        do {
                            db.execSQL("INSERT INTO state_chunks(position, payload) SELECT ?, substr(payload, ?, ?) FROM app_state WHERE id = 1",
                                arrayOf<Any>(position, offset + 1, StatePayloadChunks.MAX_CODE_POINTS))
                            position++
                            offset += StatePayloadChunks.MAX_CODE_POINTS
                        } while (offset < length)
                    }
                }
                db.execSQL("DROP TABLE app_state")
            }
        }
    }
}

/**
 * Room commits a complete immutable snapshot atomically; decoding failures propagate to the UI. `hasPlus` answers the
 * Menulet Plus entitlement from Google Play; it is asked only when a write goes past the free personal recipe allowance.
 */
class LocalRepository internal constructor(context: Context, private val database: MenuletDatabase, private val hasPlus: suspend () -> Boolean) {
    constructor(context: Context, hasPlus: suspend () -> Boolean) : this(context, MenuletDatabase.get(context), hasPlus)
    private val dao = database.stateDao()
    private val photos = File(context.applicationContext.filesDir, "photos")
    private val temporary = File(context.applicationContext.cacheDir, "backups").apply { mkdirs() }
    private val editorDrafts = File(context.applicationContext.noBackupFilesDir, "recipe-editor-drafts")
    private val followDrafts = File(context.applicationContext.noBackupFilesDir, "follow-drafts")
    private val navigationSnapshots = File(context.applicationContext.noBackupFilesDir, "navigation-snapshots")
    private val resetPreferences = listOf("recipe-search-history", "party_planning", "menulet_analytics", "coast_bar")
        .map { context.applicationContext.getSharedPreferences(it, Context.MODE_PRIVATE) }
    private val bundledParents by lazy {
        context.applicationContext.assets.open("ingredients.json").bufferedReader().use { reader ->
            StorageJson.format.parseToJsonElement(reader.readText()).jsonArray.mapNotNull { value ->
                value.jsonObject.optionalString("parent")?.let { value.jsonObject.string("id") to it }
            }.toMap()
        }
    }
    val state: Flow<AppState> = dao.observe().map { decode(it) }.flowOn(Dispatchers.IO)

    suspend fun load(): AppState = withContext(Dispatchers.IO) { decode(dao.read()) }

    suspend fun update(transform: (AppState) -> AppState) = withContext(Dispatchers.IO) {
        mutation.withLock {
            val old = load()
            val next = transform(old)
            requireRecipeAllowance(old, next)
            val chunks = encode(next, previous = old)
            currentCoroutineContext().ensureActive()
            commit(old, next, chunks)
        }
    }
    suspend fun toggleFavorite(recipeID: String) = update { current ->
        current.copy(favorites = if (current.favorites.any { it.recipe == recipeID }) current.favorites.filterNot { it.recipe == recipeID }
            else current.favorites + FavoriteRecord(recipeID))
    }
    suspend fun upsertCabinet(item: CabinetItem) = update { it.copy(cabinet = it.cabinet.filterNot { old -> old.ingredient == item.ingredient && old.brand == item.brand } + item) }
    suspend fun removeCabinet(ingredient: String, brand: String? = null) = update { it.copy(cabinet = it.cabinet.filterNot { old -> old.ingredient == ingredient && old.brand == brand }) }
    suspend fun upsertShopping(item: ShoppingItemRecord) = update { it.copy(shoppingList = it.shoppingList.filterNot { old -> old.ingredient == item.ingredient } + item) }
    suspend fun removeShopping(ingredient: String) = update { it.copy(shoppingList = it.shoppingList.filterNot { old -> old.ingredient == ingredient }) }
    suspend fun upsertJournal(entry: JournalEntry) { saveJournal(entry) }
    suspend fun deleteJournal(id: String) = update { it.copy(journal = it.journal.filterNot { old -> old.id.equals(id, true) }) }
    suspend fun upsertDrinkMenu(menu: JsonObject) = update {
        BackupValidation.menu(menu)
        it.copy(drinkMenus = it.drinkMenus.filterNot { old -> old.string("id").equals(menu.string("id"), true) } + menu,
            deletedDefaultMenuIDs = it.deletedDefaultMenuIDs.filterNot { id -> id.equals(menu.string("id"), true) })
    }
    suspend fun deleteDrinkMenu(id: String) = update { it.copy(drinkMenus = it.drinkMenus.filterNot { menu -> menu.string("id").equals(id, true) },
        deletedDefaultMenuIDs = if (id.uppercase() in BackupValidation.defaultMenuIDs) (it.deletedDefaultMenuIDs + id).distinctBy(String::uppercase) else it.deletedDefaultMenuIDs) }
    suspend fun updateSettings(settings: AppSettings) = update { it.copy(settings = settings) }

    /** Explicit user reset: keep preferences, clear every business collection, retire starter menus. */
    suspend fun clearUserData() = withContext(Dispatchers.IO) {
        mutation.withLock {
            val old = load()
            val next = clearedUserData(old)
            val chunks = encode(next)
            currentCoroutineContext().ensureActive()
            // Cancellation after SQLite commits cannot leave recoverable drafts behind. No files
            // are removed before the transaction succeeds; retrying a cleanup failure is safe.
            withContext(NonCancellable) {
                commit(old, next, chunks)
                NavigationSnapshotFile.clearAll(navigationSnapshots)
                for (preferences in resetPreferences) if (!preferences.edit().clear().commit()) throw IOException("Could not remove local user preferences")
                for (directory in listOf(photos, editorDrafts, followDrafts)) {
                    if (directory.exists() && !directory.deleteRecursively()) throw IOException("Could not remove local user files")
                }
            }
        }
    }

    suspend fun prepareImport(input: InputStream): PreparedImport {
        var completed: PreparedImport? = null
        try {
            return withContext(Dispatchers.IO) {
                val context = currentCoroutineContext()
                BackupCodec.prepare(input, temporary, ::validatePhoto, context::ensureActive).also {
                    completed = it
                    BackupValidation.validateIngredientGraphs(it.archive.toState(), bundledParents)
                    context.ensureActive()
                }
            }
        } catch (error: Throwable) {
            // withContext can discard a successful result when its caller is cancelled during dispatch.
            // Hold that result outside the IO block until delivery so its directory still has an owner.
            withContext(NonCancellable + Dispatchers.IO) { completed?.close(); runCatching { input.close() } }
            throw error
        }
    }

    /** Only invoke after the user has reviewed PreparedImport.counts and confirmed the merge. */
    suspend fun mergeImport(prepared: PreparedImport, updateNewer: Boolean = false): ImportCounts {
        val lease = prepared.retain()
        try {
            return withContext(Dispatchers.IO) {
                mutation.withLock {
                    val old = load()
                    val result = StateMerger.merge(old, prepared.archive.toState(), prepared.photoFiles.keys, updateNewer)
                    val oldEntries = old.journal.associateBy { it.id.uppercase() }
                    val sources = mutableMapOf<String, File>()
                    val next = result.state.copy(journal = result.state.journal.map { entry ->
                        val source = prepared.photoFiles[entry.id.uppercase()]
                        val oldEntry = oldEntries[entry.id.uppercase()]
                        if (source != null && entry.photo != null && (oldEntry?.photo == null || photoFile(oldEntry)?.isFile != true)) {
                            sources[entry.id.uppercase()] = source
                            entry.copy(photoRevision = UUID.randomUUID().toString())
                        } else entry
                    })
                    val chunks = encode(next) { sources[it.id.uppercase()] ?: photoFile(it) }
                    currentCoroutineContext().ensureActive()
                    val copies = next.journal.mapNotNull { entry -> sources[entry.id.uppercase()]?.let { it to photoFile(entry)!! } }
                    commit(old, next, chunks, copies)
                    result.counts
                }
            }
        } finally { lease.close() }
    }

    /** Returns an owned, complete ZIP; caller deletes it after sharing or copying to a document provider. */
    suspend fun exportBackup(): File = withContext(Dispatchers.IO) {
        mutation.withLock {
            val target = File(temporary, "Menulet-${UUID.randomUUID()}.zip")
            val partial = File(temporary, "${target.name}.partial")
            try {
                partial.outputStream().use { BackupCodec.write(load(), it, ::photoFile) }
                ensureBackup(partial.length() <= BackupValidation.MAX_BYTES, BackupFailure.TOO_LARGE)
                ensureBackup(partial.renameTo(target))
                target
            } catch (error: Throwable) { partial.delete(); throw error }
        }
    }
    suspend fun exportBackup(output: OutputStream) {
        val file = exportBackup()
        try { withContext(Dispatchers.IO) { output.use { destination -> file.inputStream().use { it.copyTo(destination) } } } }
        finally { file.delete() }
    }

    fun photoFile(entry: JournalEntry): File? {
        val path = entry.photo ?: return null
        ensureBackup(BackupValidation.isUUID(entry.id) && path == "photos/${entry.id}.jpg")
        entry.photoRevision?.let { ensureBackup(BackupValidation.isUUID(it)) }
        val revision = entry.photoRevision?.let { "-${it.uppercase()}" }.orEmpty()
        return File(photos, "${entry.id.uppercase()}$revision.jpg")
    }

    /** Input ownership transfers here. No photo means keep the saved photo unless removePhoto is true. */
    suspend fun saveJournal(entry: JournalEntry, photo: InputStream? = null, removePhoto: Boolean = false,
        keeping: PersonalRecipeRecord? = null): JournalEntry {
        try {
            return withContext(Dispatchers.IO) {
                mutation.withLock {
                    ensureBackup(!(photo != null && removePhoto) && BackupValidation.isUUID(entry.id))
                    val staged = photo?.let { File(temporary, "photo-${UUID.randomUUID()}") }
                    try {
                        val coroutine = currentCoroutineContext()
                        if (staged != null) {
                            staged.outputStream().use { output -> BackupCodec.copyBounded(photo!!, output, BackupValidation.MAX_PHOTO_BYTES, checkActive = coroutine::ensureActive) }
                            validatePhoto(staged)
                        }
                        val old = load()
                        val previous = old.journal.firstOrNull { it.id.equals(entry.id, true) }
                        val record = when {
                            staged != null -> entry.copy(photo = "photos/${entry.id}.jpg", photoRevision = UUID.randomUUID().toString())
                            removePhoto -> entry.copy(photo = null, photoRevision = null)
                            else -> entry.copy(photo = previous?.photo?.let { "photos/${entry.id}.jpg" }, photoRevision = previous?.photoRevision)
                        }
                        val next = journalWrite(old, record, keeping)
                        requireRecipeAllowance(old, next)
                        val chunks = encode(next, previous = old) { if (it.id.equals(entry.id, true) && staged != null) staged else photoFile(it) }
                        coroutine.ensureActive()
                        commit(old, next, chunks, staged?.let { listOf(it to photoFile(record)!!) }.orEmpty())
                        record
                    } finally { staged?.delete() }
                }
            }
        } finally { runCatching { photo?.close() } }
    }

    suspend fun saveJournalPhoto(entry: JournalEntry, input: InputStream): JournalEntry = saveJournal(entry, input)

    companion object {
        private val mutation = Mutex()

        /**
         * A journal entry and its optional "keep these tweaks" version are one write, so a version that does not fit
         * the free allowance keeps the entry out too. The tasting snapshot stays unchanged even though its recipe is
         * saved separately as a new personal version with another identifier.
         */
        internal fun journalWrite(old: AppState, record: JournalEntry, keeping: PersonalRecipeRecord?): AppState {
            val journal = old.copy(journal = old.journal.filterNot { it.id.equals(record.id, true) } + record)
            return keeping?.let { journal.withPersonalRecipe(it, it.recipe.optionalString("cocktailID") ?: it.id) } ?: journal
        }
    }

    /** Refuses the whole write before anything commits; Google Play is asked only for a write past the free allowance. */
    private suspend fun requireRecipeAllowance(old: AppState, next: AppState) {
        if (exceedsFreeRecipeAllowance(old, next) && !hasPlus()) throw PlusRequiredException()
    }

    private fun decode(chunks: List<StateChunk>): AppState {
        if (chunks.isEmpty()) return AppState()
        check(chunks.withIndex().all { (position, chunk) -> chunk.position == position }) { "Incomplete state snapshot" }
        return StorageJson.format.decodeFromString<AppState>(chunks.joinToString("") { it.payload })
    }
    private fun encode(state: AppState, previous: AppState? = null, resolvePhoto: (JournalEntry) -> File? = ::photoFile): List<StateChunk> {
        // Measure the real exported representation before committing. No decoding is required.
        BackupValidation.validate(BackupArchive.from(state))
        BackupValidation.validateIngredientGraphs(state, bundledParents)
        try { BackupCodec.validateExport(state, resolvePhoto) }
        catch (failure: BackupException) {
            val repairable = failure.reason == BackupFailure.TOO_LARGE || failure.reason == BackupFailure.MISSING_PHOTO
            if (!repairable || previous == null || !StateRecoveryPolicy.permits(previous, state)) throw failure
            // This exception only repairs a pre-existing problem; a valid snapshot cannot regress.
            val wasAlreadyInvalid = try { BackupCodec.validateExport(previous, ::photoFile); false }
            catch (oldFailure: BackupException) { oldFailure.reason == BackupFailure.TOO_LARGE || oldFailure.reason == BackupFailure.MISSING_PHOTO }
            if (!wasAlreadyInvalid) throw failure
        }
        return StatePayloadChunks.split(StorageJson.format.encodeToString(state)).mapIndexed(::StateChunk)
    }

    private suspend fun commit(old: AppState, next: AppState, chunks: List<StateChunk>, copies: List<Pair<File, File>> = emptyList()) {
        // Cancellation after SQLite commits cannot be allowed to delete a committed photo.
        withContext(NonCancellable) {
            val created = mutableListOf<File>()
            try {
                database.withTransaction {
                    copies.forEach { (source, target) ->
                        ensureBackup(!target.exists())
                        atomicCopy(source, target); created += target
                    }
                    dao.replace(chunks)
                }
            } catch (error: Throwable) { created.forEach(File::delete); throw error }
            // Immutable photo revisions keep the previous file intact until the state commits.
            val referenced = next.journal.mapNotNull(::photoFile).toSet()
            old.journal.mapNotNull { runCatching { photoFile(it) }.getOrNull() }.filterNot { it in referenced }.forEach { runCatching { it.delete() } }
        }
    }
    private fun validatePhoto(file: File) {
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, options)
        ensureBackup(options.outWidth > 0 && options.outHeight > 0 && options.outWidth.toLong() * options.outHeight <= 64_000_000L)
        val sample = BitmapFactory.Options().apply { inSampleSize = maxOf(1, maxOf(options.outWidth, options.outHeight) / 360) }
        val bitmap = BitmapFactory.decodeFile(file.absolutePath, sample) ?: throw BackupException(BackupFailure.INVALID)
        bitmap.recycle()
    }
    private fun atomicCopy(source: File, destination: File) {
        destination.parentFile!!.mkdirs()
        val partial = File(destination.parentFile, ".${UUID.randomUUID()}.partial")
        try {
            source.inputStream().use { input -> java.io.FileOutputStream(partial).use { output -> input.copyTo(output); output.fd.sync() } }
            ensureBackup(partial.renameTo(destination))
        } finally { partial.delete() }
    }
}
