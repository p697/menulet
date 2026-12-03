package com.ziweiliu.xiaojiudan.platform

import android.content.Context
import android.os.Build
import androidx.appcompat.app.AppCompatDelegate
import androidx.core.app.LocaleManagerCompat
import androidx.core.os.LocaleListCompat
import com.ziweiliu.xiaojiudan.data.LocalRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import java.io.File

/** Framework/AppCompat owns locale selection; Room keeps a mirror for backup and older clients. */
object LanguageController {
    private val mutex = Mutex()
    private val selection = MutableStateFlow<String?>(null)
    val language = selection.asStateFlow()

    /** Call after AppCompatActivity.onCreate and onResume; serializes with in-app selections. */
    suspend fun initialize(context: Context, repository: LocalRepository) =
        withContext(Dispatchers.Main.immediate) {
            mutex.withLock {
                val framework = current(context)
                val legacy = try { repository.load().settings.language }
                catch (cancelled: CancellationException) { throw cancelled }
                catch (_: Exception) { selection.value = framework; return@withLock }
                val migrated = withContext(Dispatchers.IO) { marker(context).isFile }
                val chosen = LanguageSelection.initialSelection(migrated, framework, legacy)
                selection.value = chosen
                // Once migration finishes, an OS change (including system) always wins over Room.
                withContext(NonCancellable) {
                    if (legacy != chosen) repository.update { it.copy(settings = it.settings.copy(language = chosen)) }
                    if (chosen != framework) AppCompatDelegate.setApplicationLocales(locales(chosen))
                    if (!migrated) markMigrated(context)
                }
            }
        }

    /** Called from the settings action; returns only after the mirror and platform agree. */
    suspend fun select(context: Context, language: String, repository: LocalRepository) =
        withContext(Dispatchers.Main.immediate) {
            require(language == "system" || language in LanguageSelection.supported)
            mutex.withLock {
                withContext(NonCancellable) {
                    repository.update { it.copy(settings = it.settings.copy(language = language)) }
                    selection.value = language
                    if (current(context) != language) AppCompatDelegate.setApplicationLocales(locales(language))
                    markMigrated(context)
                }
            }
        }

    /** Read-only for widgets: API 33 reads the OS, older versions read AppCompat's stored selection. */
    fun current(context: Context): String {
        if (Build.VERSION.SDK_INT >= 33) return LanguageSelection.canonical(
            LocaleManagerCompat.getApplicationLocales(context)[0]?.toLanguageTag())
        val live = AppCompatDelegate.getApplicationLocales()
        // After a deliberate reset, autoStoreLocales may still be flushing its previous file.
        val stored = if (live.isEmpty && selection.value == null) LocaleManagerCompat.getApplicationLocales(context) else live
        return LanguageSelection.canonical(stored[0]?.toLanguageTag())
    }

    /** Unlike Locale.getDefault(), this excludes an app override and really means device languages. */
    fun systemLanguageTags(context: Context): List<String> =
        LocaleManagerCompat.getSystemLocales(context).toLanguageTags().split(',').filter(String::isNotBlank)

    private fun locales(language: String) = if (language == "system") LocaleListCompat.getEmptyLocaleList()
        else LocaleListCompat.forLanguageTags(language)

    // Not backed up: after a device restore the Room mirror is handed off again if the OS has no choice.
    private fun marker(context: Context) = File(context.applicationContext.noBackupFilesDir, "app-language-handoff-v1")
    private suspend fun markMigrated(context: Context) = withContext(Dispatchers.IO) {
        val file = marker(context)
        if (!file.isFile) { file.parentFile!!.mkdirs(); file.writeText("1") }
    }
}
