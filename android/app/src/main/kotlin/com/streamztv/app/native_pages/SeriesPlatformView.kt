package com.streamztv.app.native_pages

import android.content.Context
import android.content.Intent
import android.text.Editable
import android.text.TextWatcher
import android.view.KeyEvent
import android.view.LayoutInflater
import android.view.View
import android.view.inputmethod.InputMethodManager
import android.widget.EditText
import android.widget.ProgressBar
import android.widget.TextView
import android.util.Log
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.streamztv.app.DataEngine
import com.streamztv.app.MainActivity
import com.streamztv.app.R
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class SeriesPlatformViewFactory(
    private val messenger: BinaryMessenger,
    private val dataEngine: DataEngine
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        return SeriesPlatformView(context, messenger, dataEngine)
    }
}

class SeriesPlatformView(
    private val context: Context,
    messenger: BinaryMessenger,
    private val dataEngine: DataEngine
) : PlatformView {
    private object kotlinLog {
        fun d(tag: String, message: String) = Log.d(tag, message)
    }

    private val view: View = LayoutInflater.from(context).inflate(R.layout.activity_series, null)
    private val scope = CoroutineScope(Dispatchers.Main + SupervisorJob())
    private val channel = MethodChannel(messenger, "com.streamztv/series_view")

    companion object {
        private const val PAGE_SIZE = 40
        private const val GRID_COLS = 4
        private const val KEY_THROTTLE_MS = 50L
    }

    private enum class Zone { CAT_LIST, SEARCH, GRID }
    private var zone = Zone.CAT_LIST
    private var catIdx = 0
    private var gridIdx = 0
    private var lastDpadEventAt = 0L
    private var prevZone: Zone? = null
    @Volatile private var sidebarFocusRequestInFlight = false

    private var displayedSeries = mutableListOf<MediaCard>()
    private var selectedCategory = "ALL"
    private var currentOffset = 0
    private var totalCount = 0
    private var isLoadingMore = false
    private var isInitialLoad = false

    private val searchEdit: EditText = view.findViewById(R.id.main_search)
    private val catRecycler: RecyclerView = view.findViewById(R.id.cat_recycler)
    private val gridRecycler: RecyclerView = view.findViewById(R.id.grid_recycler)
    private val loadingBar: ProgressBar = view.findViewById(R.id.loading_bar)
    private val emptyView: TextView = view.findViewById(R.id.empty_view)

    private lateinit var catAdapter: CategoryAdapter
    private lateinit var gridAdapter: MediaCardAdapter

    init {
        view.findViewById<View>(R.id.sidebar_panel)?.visibility = View.GONE

        setupAdapters()
        setupSearch()
        setupInfiniteScroll()
        setupFocusYields()
        setupDpadRouting()
        loadCategories()
        MainActivity.activeSeriesView = this
        MainActivity.activePage = "series"
    }

    private fun setupFocusYields() {
        val returnToSidebar = View.OnKeyListener { _, keyCode, event ->
            if (event.action == KeyEvent.ACTION_DOWN && keyCode == KeyEvent.KEYCODE_DPAD_LEFT) {
                requestSidebarFocus()
                return@OnKeyListener true
            }
            false
        }
        searchEdit.setOnKeyListener(returnToSidebar)
    }

    private fun setupDpadRouting() {
        view.isFocusable = true
        view.isFocusableInTouchMode = true
        // REMOVED: view.requestFocus() - causes focus conflict on first app launch
        // Focus is properly set by moveFocusToCategory(0) when categories load

        val keyRouter = View.OnKeyListener { _, keyCode, event -> handleDpadKey(keyCode, event) }
        catRecycler.isFocusable = true
        gridRecycler.isFocusable = true
        searchEdit.showSoftInputOnFocus = false
        catRecycler.setOnKeyListener(keyRouter)
        gridRecycler.setOnKeyListener(keyRouter)
        searchEdit.setOnKeyListener(keyRouter)
        view.setOnKeyListener(keyRouter)
    }

    private fun setSearchFieldActive(active: Boolean, showKeyboard: Boolean = false) {
        val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as InputMethodManager
        if (active) {
            searchEdit.isFocusable = true
            searchEdit.isFocusableInTouchMode = true
            searchEdit.isCursorVisible = true
            searchEdit.requestFocus()
            if (showKeyboard) {
                imm.showSoftInput(searchEdit, InputMethodManager.SHOW_IMPLICIT)
            }
        } else {
            searchEdit.clearFocus()
            searchEdit.isCursorVisible = false
            searchEdit.isFocusableInTouchMode = false
            searchEdit.isFocusable = false
            imm.hideSoftInputFromWindow(searchEdit.windowToken, 0)
        }
    }

    private fun syncZoneWithFocusedView() {
        val focused = view.findFocus() ?: return
        when {
            focused === searchEdit -> zone = Zone.SEARCH
            isDescendantOf(catRecycler, focused) -> {
                zone = Zone.CAT_LIST
                val holder = catRecycler.findContainingViewHolder(focused)
                val idx = holder?.bindingAdapterPosition ?: RecyclerView.NO_POSITION
                if (idx != RecyclerView.NO_POSITION) catIdx = idx
            }
            isDescendantOf(gridRecycler, focused) -> {
                zone = Zone.GRID
                val holder = gridRecycler.findContainingViewHolder(focused)
                val idx = holder?.bindingAdapterPosition ?: RecyclerView.NO_POSITION
                if (idx != RecyclerView.NO_POSITION) gridIdx = idx
            }
        }
    }

    private fun isDescendantOf(parent: View, child: View): Boolean {
        var cur: View? = child
        while (cur != null) {
            if (cur === parent) return true
            val p = cur.parent
            cur = if (p is View) p else null
        }
        return false
    }

    private fun shouldThrottleKey(keyCode: Int): Boolean {
        val isDpad = keyCode == KeyEvent.KEYCODE_DPAD_UP ||
            keyCode == KeyEvent.KEYCODE_DPAD_DOWN ||
            keyCode == KeyEvent.KEYCODE_DPAD_LEFT ||
            keyCode == KeyEvent.KEYCODE_DPAD_RIGHT ||
            keyCode == KeyEvent.KEYCODE_DPAD_CENTER ||
            keyCode == KeyEvent.KEYCODE_ENTER ||
            keyCode == KeyEvent.KEYCODE_NUMPAD_ENTER
        if (!isDpad) return false
        val now = android.os.SystemClock.elapsedRealtime()
        if (now - lastDpadEventAt < KEY_THROTTLE_MS) return true
        lastDpadEventAt = now
        return false
    }

    internal fun handleDpadKey(keyCode: Int, event: KeyEvent): Boolean {
        kotlinLog.d("DPAD_DEBUG", "dispatchKeyEvent received: ${event.keyCode} action: ${event.action}")
        syncZoneWithFocusedView()

        if (event.action == KeyEvent.ACTION_UP) {
            if (zone == Zone.SEARCH && (keyCode == KeyEvent.KEYCODE_DPAD_CENTER ||
                                        keyCode == KeyEvent.KEYCODE_ENTER ||
                                        keyCode == KeyEvent.KEYCODE_NUMPAD_ENTER)) {
                return true
            }
            return false
        }

        if (event.action != KeyEvent.ACTION_DOWN) return false
        if (keyCode == KeyEvent.KEYCODE_BACK) {
            if (zone == Zone.GRID) {
                if (prevZone == Zone.SEARCH) moveFocusToSearch()
                else moveFocusToCategory(catIdx)
                return true
            }
            requestSidebarFocus()
            return true
        }
        if (shouldThrottleKey(keyCode)) return true
        return when (zone) {
            Zone.SEARCH -> handleSearchZoneKey(keyCode)
            Zone.CAT_LIST -> handleCategoryZoneKey(keyCode)
            Zone.GRID -> handleGridZoneKey(keyCode)
        }
    }

    private fun handleSearchZoneKey(keyCode: Int): Boolean {
        return when (keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                requestSidebarFocus()
                true
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                moveFocusToCategory(catIdx)
                true
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (displayedSeries.isNotEmpty()) {
                    moveFocusToGrid(gridIdx)
                    true
                } else false
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                setSearchFieldActive(active = true, showKeyboard = true)
                true
            }
            else -> false
        }
    }

    private fun handleCategoryZoneKey(keyCode: Int): Boolean {
        return when (keyCode) {
            KeyEvent.KEYCODE_DPAD_UP -> {
                if (catIdx > 0) {
                    moveFocusToCategory(catIdx - 1)
                } else {
                    moveFocusToSearch()
                }
                true
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                val next = (catIdx + 1).coerceAtMost(catAdapter.itemCount - 1)
                moveFocusToCategory(next)
                true
            }
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                requestSidebarFocus()
                true
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (displayedSeries.isNotEmpty()) {
                    prevZone = Zone.CAT_LIST
                    moveFocusToGrid(gridIdx)
                    true
                } else false
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                selectCategoryAt(catIdx)
                true
            }
            else -> false
        }
    }

    private fun handleGridZoneKey(keyCode: Int): Boolean {
        if (displayedSeries.isEmpty()) return false
        return when (keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                if (gridIdx % GRID_COLS == 0) {
                    moveFocusToCategory(catIdx)
                } else {
                    moveFocusToGrid(gridIdx - 1)
                }
                true
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                val next = gridIdx + 1
                if (next < displayedSeries.size) moveFocusToGrid(next)
                true
            }
            KeyEvent.KEYCODE_DPAD_UP -> {
                val next = gridIdx - GRID_COLS
                if (next >= 0) moveFocusToGrid(next) else moveFocusToSearch()
                true
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                val next = gridIdx + GRID_COLS
                if (next < displayedSeries.size) moveFocusToGrid(next)
                true
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                openDetail(displayedSeries[gridIdx.coerceIn(0, displayedSeries.lastIndex)])
                true
            }
            else -> false
        }
    }

    private fun moveFocusToSearch() {
        zone = Zone.SEARCH
        catAdapter.setFocused(-1)
        gridAdapter.setFocused(-1)
        setSearchFieldActive(active = true, showKeyboard = false)
    }
    private var pendingCategoryFocus: Int? = null

    internal fun moveFocusToCategory(index: Int) {
        if (catAdapter.itemCount == 0) {
            pendingCategoryFocus = index
            // CRITICAL FIX: Still request focus on RecyclerView to steal from Flutter
            catRecycler.requestFocus()
            return
        }
        zone = Zone.CAT_LIST
        catIdx = index.coerceIn(0, catAdapter.itemCount - 1)
        setSearchFieldActive(active = false)
        
        // Update visual focus (white highlight) - follows navigation immediately
        catAdapter.setFocused(catIdx)
        gridAdapter.setFocused(-1)
        
        // Also update selected state (blue color) to follow navigation visually
        // BUT do NOT load the grid - that only happens on ENTER via selectCategoryAt()
        val item = catAdapter.currentList.getOrNull(catIdx)
        if (item != null) {
            catAdapter.setSelected(item.itemKey)
        }
        
        catRecycler.requestFocus()

        // CRITICAL FIX: Request focus on the specific item view, not just the RecyclerView
        catRecycler.post {
            val holder = catRecycler.findViewHolderForAdapterPosition(catIdx)
            holder?.itemView?.requestFocus()
        }

        val lm = catRecycler.layoutManager as? LinearLayoutManager
        if (lm != null) {
            val first = lm.findFirstCompletelyVisibleItemPosition()
            val last  = lm.findLastCompletelyVisibleItemPosition()
            if (catIdx < first) {
                lm.scrollToPositionWithOffset(catIdx, 0)
            } else if (catIdx > last) {
                lm.scrollToPosition(catIdx)
            }
        } else {
            catRecycler.scrollToPosition(catIdx)
        }
    }

    private fun moveFocusToGrid(index: Int) {
        if (displayedSeries.isEmpty()) return
        zone = Zone.GRID
        gridIdx = index.coerceIn(0, displayedSeries.lastIndex)
        setSearchFieldActive(active = false)
        catAdapter.setFocused(-1)
        gridAdapter.setFocused(gridIdx)
        (gridRecycler.layoutManager as? GridLayoutManager)?.scrollToPositionWithOffset(gridIdx, 60)
        // Request focus on the specific grid item after layout
        gridRecycler.post {
            val holder = gridRecycler.findViewHolderForAdapterPosition(gridIdx)
            holder?.itemView?.requestFocus()
            // Ensure zone is GRID after focus completes
            zone = Zone.GRID
        }
    }

    private fun selectCategoryAt(index: Int) {
        val item = catAdapter.currentList.getOrNull(index) ?: return
        zone = Zone.CAT_LIST
        catIdx = index
        setSearchFieldActive(active = false)
        if (selectedCategory != item.itemKey) {
            selectedCategory = item.itemKey
            searchEdit.setText("")
            catAdapter.setSelected(item.itemKey)
            loadPage(reset = true)
        }
    }

    private fun requestSidebarFocus() {
        if (sidebarFocusRequestInFlight) return
        sidebarFocusRequestInFlight = true
        channel.invokeMethod("focusSidebar", null, object : MethodChannel.Result {
            override fun success(result: Any?) { sidebarFocusRequestInFlight = false }
            override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) { sidebarFocusRequestInFlight = false }
            override fun notImplemented() { sidebarFocusRequestInFlight = false }
        })
    }

    private fun setupAdapters() {
        catAdapter = CategoryAdapter { item, idx ->
            zone = Zone.CAT_LIST
            catIdx = idx
            val k = item.itemKey
            if (selectedCategory != k) {
                selectedCategory = k
                searchEdit.setText("")
                catAdapter.setSelected(k)
                loadPage(reset = true)
            }
        }
        catRecycler.layoutManager = LinearLayoutManager(context, LinearLayoutManager.VERTICAL, false)
        catRecycler.adapter = catAdapter
        // CRITICAL FIX: Disable item animator to prevent collision/glitches during rapid scroll
        catRecycler.itemAnimator = null

        gridAdapter = MediaCardAdapter(
            cols = GRID_COLS,
            onFocus = { _, idx -> zone = Zone.GRID; gridIdx = idx; catAdapter.setFocused(-1) },
            onOpen = { item, _ -> openDetail(item) }
        )
        gridRecycler.layoutManager = GridLayoutManager(context, GRID_COLS)
        gridRecycler.adapter = gridAdapter
        // REMOVED: FOCUS_BLOCK_DESCENDANTS was preventing grid items from handling Enter key
        // Grid items need to receive focus directly for onClick to work properly
    }

    private fun setupSearch() {
        searchEdit.addTextChangedListener(object : TextWatcher {
            override fun afterTextChanged(s: Editable?) {
                val q = s?.toString()?.trim() ?: ""
                if (q.isEmpty()) loadPage(reset = true) else searchSeries(q)
            }
            override fun beforeTextChanged(s: CharSequence?, start: Int, count: Int, after: Int) {}
            override fun onTextChanged(s: CharSequence?, start: Int, before: Int, count: Int) {}
        })
        // Keep search disabled by default so first card-open cannot be hijacked by IME.
        setSearchFieldActive(active = false)
        searchEdit.setOnEditorActionListener { _, actionId, event ->
            // FIX: return true (consumed) for any hardware key event that reaches here.
            if (event != null) return@setOnEditorActionListener true

            // Only respond to on-screen keyboard Search/Done/Next buttons
            if (actionId == android.view.inputmethod.EditorInfo.IME_ACTION_SEARCH ||
                actionId == android.view.inputmethod.EditorInfo.IME_ACTION_DONE ||
                actionId == android.view.inputmethod.EditorInfo.IME_ACTION_NEXT) {
                setSearchFieldActive(active = false)
                if (displayedSeries.isNotEmpty()) {
                    prevZone = Zone.SEARCH
                    moveFocusToGrid(0)
                } else {
                    moveFocusToCategory(catIdx)
                }
                return@setOnEditorActionListener true
            }
            false
        }
    }

    private fun setupInfiniteScroll() {
        gridRecycler.addOnScrollListener(object : RecyclerView.OnScrollListener() {
            override fun onScrolled(rv: RecyclerView, dx: Int, dy: Int) {
                val lm = rv.layoutManager as? GridLayoutManager ?: return
                val last = lm.findLastVisibleItemPosition()
                val total = lm.itemCount
                if (!isLoadingMore && last >= total - (4 * 3)) {
                    if (currentOffset < this@SeriesPlatformView.totalCount) {
                        loadPage(reset = false)
                    }
                }
            }
        })
    }

    private fun loadCategories() {
        scope.launch {
            val cats = withContext(Dispatchers.IO) { dataEngine.getSeriesCategories() }

            val list = mutableListOf<CatListItem>()
            list.add(CatListItem.Fixed("ALL", "ALL SERIES", 0))
            list.add(CatListItem.Fixed("FAVOURITES", "FAVOURITES", 0))
            cats.forEach { name ->
                if (name != "ALL" && name != "FAVOURITES") {
                    list.add(CatListItem.Fixed(name, name, 0))
                }
            }
            catAdapter.submitList(list) {
                val focusTarget = pendingCategoryFocus ?: catIdx
                pendingCategoryFocus = null
                catAdapter.setSelected("ALL")
                moveFocusToCategory(focusTarget)
            }

            loadPage(reset = true)
        }
    }

    private fun loadPage(reset: Boolean) {
        if (reset) {
            currentOffset = 0
            displayedSeries.clear()
            gridAdapter.submitList(emptyList())
        }
        if (isLoadingMore || isInitialLoad) return

        if (reset) {
            isInitialLoad = true
            loadingBar.visibility = View.VISIBLE
            emptyView.visibility = View.GONE
        } else {
            isLoadingMore = true
        }

        scope.launch {
            try {
                val (count, rawItems) = withContext(Dispatchers.IO) {
                    val c = dataEngine.getSeriesCount(selectedCategory)
                    val s = dataEngine.getSeriesPage(selectedCategory, PAGE_SIZE, currentOffset)
                    Pair(c, s)
                }
                totalCount = count
                currentOffset += rawItems.size

                val cards = rawItems.map { s ->
                    MediaCard(
                        id = (s["seriesId"] as? String) ?: "",
                        name = (s["name"] as? String) ?: "",
                        coverUrl = (s["coverUrl"] as? String) ?: "",
                        rating = ((s["rating"] as? Number)?.toDouble()) ?: 0.0,
                        categoryName = (s["category"] as? String) ?: ""
                    )
                }
                displayedSeries.addAll(cards)
                gridAdapter.submitList(displayedSeries.toList())
                if (zone == Zone.GRID && displayedSeries.isNotEmpty()) {
                    moveFocusToGrid(gridIdx.coerceAtMost(displayedSeries.lastIndex))
                }

                loadingBar.visibility = View.GONE
                if (displayedSeries.isEmpty()) {
                    emptyView.visibility = View.VISIBLE
                    emptyView.text = if (selectedCategory == "FAVOURITES") "No Favourites yet." else "No series found."
                } else {
                    emptyView.visibility = View.GONE
                    gridRecycler.visibility = View.VISIBLE
                }
            } catch (e: Exception) {
                loadingBar.visibility = View.GONE
                emptyView.visibility = View.VISIBLE
                emptyView.text = "Error loading series"
            } finally {
                isInitialLoad = false
                isLoadingMore = false
            }
        }
    }

    private fun searchSeries(query: String) {
        scope.launch {
            loadingBar.visibility = View.VISIBLE
            try {
                val rawItems = withContext(Dispatchers.IO) {
                    dataEngine.searchSeries(query, 200, 0)
                }
                val cards = rawItems.map { s ->
                    MediaCard(
                        id = (s["seriesId"] as? String) ?: "",
                        name = (s["name"] as? String) ?: "",
                        coverUrl = (s["coverUrl"] as? String) ?: "",
                        rating = ((s["rating"] as? Number)?.toDouble()) ?: 0.0
                    )
                }
                displayedSeries = cards.toMutableList()
                gridAdapter.submitList(displayedSeries.toList())
                if (zone == Zone.GRID && displayedSeries.isNotEmpty()) {
                    moveFocusToGrid(gridIdx.coerceAtMost(displayedSeries.lastIndex))
                }
                if (displayedSeries.isEmpty()) {
                    gridRecycler.visibility = View.GONE
                    emptyView.visibility = View.VISIBLE
                    emptyView.text = "No results found."
                } else {
                    gridRecycler.visibility = View.VISIBLE
                    emptyView.visibility = View.GONE
                }
            } catch (_: Exception) {
            } finally {
                loadingBar.visibility = View.GONE
            }
        }
    }

    private fun openDetail(item: MediaCard) {
        val ctx = view.context
        // FIX: Use view.context directly - MainActivity.instance can be null during lifecycle transitions
        val intent = Intent(ctx, SeriesDetailActivity::class.java).apply {
            putExtra(SeriesDetailActivity.EXTRA_SERIES_ID, item.id)
            putExtra(SeriesDetailActivity.EXTRA_NAME, item.name)
            putExtra(SeriesDetailActivity.EXTRA_COVER_URL, item.coverUrl)
            putExtra(SeriesDetailActivity.EXTRA_RATING, item.rating)
        }
        // Use MainActivity.instance if available, otherwise use context directly
        val activity = MainActivity.instance
        if (activity != null) {
            activity.startActivity(intent)
        } else {
            // Fallback: add FLAG_ACTIVITY_NEW_TASK if starting from non-activity context
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            ctx.startActivity(intent)
        }
    }

    override fun getView(): View {
        return view
    }

    override fun dispose() {
        if (MainActivity.activeSeriesView == this) {
            MainActivity.activeSeriesView = null
            // CRITICAL FIX: Do NOT reset activePage to "home" here.
            // The new page's setActivePage() call should control this.
            // If we set it to "home", we race with the new page initialization
            // and cause D-pad events to route to wrong handler.
        }
        scope.cancel()
    }
}
