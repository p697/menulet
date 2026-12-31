package com.ziweiliu.xiaojiudan

import android.os.Bundle
import android.content.Intent
import android.util.Log
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.lifecycle.lifecycleScope
import com.ziweiliu.xiaojiudan.platform.LanguageController
import com.ziweiliu.xiaojiudan.reminder.DailyReminders
import com.ziweiliu.xiaojiudan.ui.MenuletApp
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

class MainActivity : AppCompatActivity() {
    private val model: MenuletViewModel by viewModels()
    private var incomingRoute by mutableStateOf<String?>(null)
    private var incomingVersion by mutableLongStateOf(0L)
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        incomingRoute = intent?.dataString
        incomingVersion = savedInstanceState?.getLong("incoming-route-version") ?: 0L
        ProductAnalytics.start(this)
        enableEdgeToEdge()
        lifecycleScope.launch {
            synchronizeLanguage()
            setContent { MenuletApp(model, incomingRoute, incomingVersion) }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // A launcher tap brings the existing editor forward without resetting its draft.
        if (intent.data != null) { incomingRoute = intent.dataString; incomingVersion++ }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        outState.putLong("incoming-route-version", incomingVersion)
        super.onSaveInstanceState(outState)
    }

    override fun onResume() {
        super.onResume()
        lifecycleScope.launch { synchronizeLanguage() }
        model.plus.onForeground()
        DailyReminders.opened(this)
    }

    override fun onStart() { super.onStart(); DailyReminders.isInFront = true }
    override fun onStop() { DailyReminders.isInFront = false; super.onStop() }

    private suspend fun synchronizeLanguage() {
        try { LanguageController.initialize(this, model.repository) }
        catch (cancelled: CancellationException) { throw cancelled }
        catch (error: Exception) {
            // The existing data error UI remains reachable even when its Room mirror cannot update.
            Log.w("MenuletLanguage", "Could not synchronize the saved app language", error)
        }
    }
}
