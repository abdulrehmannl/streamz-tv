package com.streamztv.app


import com.streamztv.app.native_pages.NativePrefHelper
import android.content.Intent
import android.os.Bundle
import android.util.Log
import android.view.KeyEvent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.lifecycle.lifecycleScope
import java.lang.ref.WeakReference

class MainActivity : FlutterActivity() {
    private object kotlinLog {
        fun d(tag: String, message: String) = Log.d(tag, message)
    }
    companion object {
        private var instanceRef: WeakReference<MainActivity>? = null
        var instance: MainActivity? 
            get() = instanceRef?.get()
            private set(value) { instanceRef = if (value != null) WeakReference(value) else null }
        var methodChannel: MethodChannel? = null
        private var activeVodViewRef: WeakReference<com.streamztv.app.native_pages.VodPlatformView>? = null
        private var activeSeriesViewRef: WeakReference<com.streamztv.app.native_pages.SeriesPlatformView>? = null
        
        var activeVodView: com.streamztv.app.native_pages.VodPlatformView?
            get() = activeVodViewRef?.get()
            set(value) { activeVodViewRef = if (value != null) WeakReference(value) else null }
            
        var activeSeriesView: com.streamztv.app.native_pages.SeriesPlatformView?
            get() = activeSeriesViewRef?.get()
            set(value) { activeSeriesViewRef = if (value != null) WeakReference(value) else null }
            
        var activePage: String = "home"
        var isVod: Boolean = false
        var isSeries: Boolean = false

        fun updateActivePage(page: String) {
            activePage = page
            isVod = (page == "vod")
            isSeries = (page == "series")
        }
    }

    private val CHANNEL = "com.streamztv/data_engine"
    private lateinit var dataEngine: DataEngine

    override fun onCreate(savedInstanceState: Bundle?) {
        instance = this
        // FIX: Use applicationContext to prevent memory leak - DataEngine lives beyond Activity lifecycle
        dataEngine = DataEngine(applicationContext)
        super.onCreate(savedInstanceState)
    }

    /** Accessor so detail Activities can share the singleton DB connection. */
    fun getDataEngine(): DataEngine = dataEngine

    override fun onDestroy() {
        if (instance === this) instance = null
        // Clean up MethodChannel to prevent memory leak
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        
        // FIX: Clear active platform view references to prevent context leaks
        // These are WeakReferences but we explicitly null them when activity dies
        activeVodView = null
        activeSeriesView = null
        
        super.onDestroy()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // BACK fix: FlutterActivity eats BACK before detail activities can see it.
        // So we manually forward BACK to whichever detail activity is alive.
        if (event.keyCode == KeyEvent.KEYCODE_BACK) {
            val vod = com.streamztv.app.native_pages.VodDetailActivity.instance
            val series = com.streamztv.app.native_pages.SeriesDetailActivity.instance
            if (vod != null) { vod.finish(); return true }
            if (series != null) { series.finish(); return true }
            return super.dispatchKeyEvent(event)
        }

        kotlinLog.d("DPAD_DEBUG", "dispatchKeyEvent received: ${event.keyCode} action: ${event.action}")
        kotlinLog.d("DPAD_DEBUG", "activePage=$activePage vod=${activeVodView != null} series=${activeSeriesView != null}")

        // FIX 7: When on a native tab (vod/series), intercept D-pad AND back key and
        // route them to the platform view. BACK in the platform view calls
        // requestSidebarFocus() which returns control to Flutter and resets activePage
        // to "home". Without this, KEYCODE_BACK was never reaching the platform view.
        val isInterceptKey = when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_UP,
            KeyEvent.KEYCODE_DPAD_DOWN,
            KeyEvent.KEYCODE_DPAD_LEFT,
            KeyEvent.KEYCODE_DPAD_RIGHT,
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> true
            KeyEvent.KEYCODE_BACK        -> activePage == "vod" || activePage == "series"
            else                         -> false
        }

        if (isInterceptKey) {
            if (event.action == KeyEvent.ACTION_DOWN || event.action == KeyEvent.ACTION_UP) {
                when (activePage) {
                    "vod"    -> activeVodView?.handleDpadKey(event.keyCode, event)
                    "series" -> activeSeriesView?.handleDpadKey(event.keyCode, event)
                    "home"   -> return super.dispatchKeyEvent(event)
                }
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        dataEngine.clearCaches()
    }

    override fun onLowMemory() {
        super.onLowMemory()
        dataEngine.clearCaches()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        flutterEngine.platformViewsController.registry.registerViewFactory(
            "vod_view",
            com.streamztv.app.native_pages.VodPlatformViewFactory(flutterEngine.dartExecutor.binaryMessenger, dataEngine)
        )
        flutterEngine.platformViewsController.registry.registerViewFactory(
            "series_view",
            com.streamztv.app.native_pages.SeriesPlatformViewFactory(flutterEngine.dartExecutor.binaryMessenger, dataEngine)
        )

        val mc = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel = mc
        mc.setMethodCallHandler { call, result ->
            when (call.method) {

                "setFavorites" -> {
                    val ids = call.argument<List<String>>("ids") ?: emptyList()
                    dataEngine.setFavorites(ids)
                    result.success(true)
                }
                "toggleFavorite" -> {
                    val id = call.argument<String>("id") ?: ""
                    val isFav = dataEngine.toggleFavorite(id)
                    result.success(isFav)
                }
                "syncChannels" -> {
                    val serverUrl = call.argument<String>("serverUrl") ?: ""
                    val username  = call.argument<String>("username")  ?: ""
                    val password  = call.argument<String>("password")  ?: ""
                    NativePrefHelper.saveLogin(this, serverUrl, username, password)
                    dataEngine.syncChannels(serverUrl, username, password) { success, error ->
                        runOnUiThread {
                            if (success) result.success(true)
                            else result.error("SYNC_ERROR", error, null)
                        }
                    }
                }
                "getCategories" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getCategories()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getChannels" -> {
                    val category    = call.argument<String>("category")       ?: "General"
                    val limit       = call.argument<Int>("limit")             ?: 30
                    val offset      = call.argument<Int>("offset")            ?: 0
                    val favoriteIds = call.argument<List<String>>("favoriteIds") ?: emptyList()
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getChannels(category, limit, offset, favoriteIds)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "searchChannels" -> {
                    val query  = call.argument<String>("query")  ?: ""
                    val limit  = call.argument<Int>("limit")     ?: 30
                    val offset = call.argument<Int>("offset")    ?: 0
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.searchChannels(query, limit, offset)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getCategoryCounts" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getCategoryCounts()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getChannelCount" -> {
                    val category    = call.argument<String>("category")       ?: "General"
                    val favoriteIds = call.argument<List<String>>("favoriteIds") ?: emptyList()
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getChannelCount(category, favoriteIds)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "syncEpg" -> {
                    val epgUrl   = call.argument<String>("epgUrl")   ?: ""
                    val clearOld = call.argument<Boolean>("clearOld") ?: true
                    dataEngine.syncEpg(epgUrl, clearOld) { success, error ->
                        runOnUiThread {
                            if (success) result.success(true)
                            else result.error("SYNC_EPG_ERROR", error, null)
                        }
                    }
                }
                "getEpgForChannel" -> {
                    val channelId = call.argument<String>("channelId") ?: ""
                    val name      = call.argument<String>("name")
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getEpgForChannel(channelId, name)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getEpgForChannelsBatch" -> {
                    val channelIds = call.argument<List<String>>("channelIds") ?: emptyList()
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getEpgForChannelsBatch(channelIds)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getEpgStats" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getEpgStats()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getDisplayNameMap" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getDisplayNameMap()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "syncVod" -> {
                    val serverUrl = call.argument<String>("serverUrl") ?: ""
                    val username  = call.argument<String>("username")  ?: ""
                    val password  = call.argument<String>("password")  ?: ""
                    NativePrefHelper.saveLogin(this, serverUrl, username, password)
                    dataEngine.syncVod(serverUrl, username, password) { success, error ->
                        runOnUiThread {
                            if (success) result.success(true)
                            else result.error("SYNC_VOD_ERROR", error, null)
                        }
                    }
                }
                "isVodCacheValid" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.isVodCacheValid()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getVodCategories" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getVodCategories()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getVodPage" -> {
                    val category = call.argument<String>("category") ?: "ALL"
                    val limit    = call.argument<Int>("limit")       ?: 8
                    val offset   = call.argument<Int>("offset")      ?: 0
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getVodPage(category, limit, offset)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getVodCount" -> {
                    val category = call.argument<String>("category") ?: "ALL"
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getVodCount(category)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "toggleVodFavorite" -> {
                    val id = call.argument<String>("id") ?: ""
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.toggleVodFavorite(id)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getVodFavorites" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getVodFavorites()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "searchVod" -> {
                    val query  = call.argument<String>("query")  ?: ""
                    val limit  = call.argument<Int>("limit")     ?: 20
                    val offset = call.argument<Int>("offset")    ?: 0
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.searchVod(query, limit, offset)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "syncSeries" -> {
                    val serverUrl = call.argument<String>("serverUrl") ?: ""
                    val username  = call.argument<String>("username")  ?: ""
                    val password  = call.argument<String>("password")  ?: ""
                    NativePrefHelper.saveLogin(this, serverUrl, username, password)
                    dataEngine.syncSeries(serverUrl, username, password) { success, error ->
                        runOnUiThread {
                            if (success) result.success(true)
                            else result.error("SYNC_SERIES_ERROR", error, null)
                        }
                    }
                }
                "isSeriesCacheValid" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.isSeriesCacheValid()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getSeriesCategories" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getSeriesCategories()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getSeriesPage" -> {
                    val category = call.argument<String>("category") ?: "ALL"
                    val limit    = call.argument<Int>("limit")       ?: 8
                    val offset   = call.argument<Int>("offset")      ?: 0
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getSeriesPage(category, limit, offset)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getSeriesCount" -> {
                    val category = call.argument<String>("category") ?: "ALL"
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getSeriesCount(category)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "toggleSeriesFavorite" -> {
                    val id = call.argument<String>("id") ?: ""
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.toggleSeriesFavorite(id)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "getSeriesFavorites" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.getSeriesFavorites()
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "searchSeries" -> {
                    val query  = call.argument<String>("query")  ?: ""
                    val limit  = call.argument<Int>("limit")     ?: 20
                    val offset = call.argument<Int>("offset")    ?: 0
                    lifecycleScope.launch(Dispatchers.IO) {
                        val data = dataEngine.searchSeries(query, limit, offset)
                        withContext(Dispatchers.Main) { result.success(data) }
                    }
                }
                "openPlayer" -> {
                    val streamUrl = call.argument<String>("streamUrl") ?: ""
                    val title     = call.argument<String>("title")     ?: ""
                    val isLive    = call.argument<Boolean>("isLive")   ?: true
                    val intent = Intent(this, com.streamztv.app.native_pages.PlayerActivity::class.java).apply {
                        putExtra("streamUrl", streamUrl)
                        putExtra("title", title)
                        putExtra("isLive", isLive)
                        // No NEW_TASK / SINGLE_TOP — player must share the same task as MainActivity
                    }
                    startActivity(intent)
                    result.success(true)
                }
                "switchStream" -> {
                    val streamUrl = call.argument<String>("streamUrl") ?: ""
                    val title     = call.argument<String>("title")     ?: ""
                    val existing  = com.streamztv.app.native_pages.PlayerActivity.instance
                    if (existing != null) {
                        // Player already open — swap stream in-place, no new back-stack entry
                        existing.switchStream(streamUrl, title)
                    } else {
                        // No player open yet — launch normally
                        val intent = Intent(this, com.streamztv.app.native_pages.PlayerActivity::class.java).apply {
                            putExtra("streamUrl", streamUrl)
                            putExtra("title", title)
                            putExtra("isLive", true)
                        }
                        startActivity(intent)
                    }
                    result.success(true)
                }
                "openVodPage" -> {
                    // Shift focus into the VOD category list so user doesn't have
                    // to press Right manually after pressing Enter on the sidebar.
                    activeVodView?.let { vod ->
                        vod.getView().post { vod.moveFocusToCategory(0) }
                    }
                    result.success(true)
                }
                "openSeriesPage" -> {
                    activeSeriesView?.let { series ->
                        series.getView().post { series.moveFocusToCategory(0) }
                    }
                    result.success(true)
                }
                "setActivePage" -> {
                    updateActivePage(call.argument<String>("page") ?: "home")
                    kotlinLog.d("DPAD_DEBUG", "setActivePage called: $activePage")
                    result.success(true)
                }
                "clearAllData" -> {
                    lifecycleScope.launch(Dispatchers.IO) {
                        try {
                            dataEngine.clearAllData()
                            withContext(Dispatchers.Main) { result.success(true) }
                        } catch (e: Exception) {
                            withContext(Dispatchers.Main) { result.error("CLEAR_ERROR", e.message, null) }
                        }
                    }
                }

                else -> result.notImplemented()
            }
        }
    }
}