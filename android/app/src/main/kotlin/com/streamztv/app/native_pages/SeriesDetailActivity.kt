package com.streamztv.app.native_pages

import com.streamztv.app.R
import com.streamztv.app.DataEngine
import com.streamztv.app.native_pages.ApiService
import android.content.Intent
import android.graphics.Color
import android.os.Bundle
import android.view.KeyEvent
import android.view.LayoutInflater
import android.view.View
import android.widget.*
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import androidx.recyclerview.widget.GridLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.bumptech.glide.Glide
import com.bumptech.glide.load.engine.DiskCacheStrategy
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class SeriesDetailActivity : AppCompatActivity() {

    companion object {
        var instance: SeriesDetailActivity? = null
        const val EXTRA_SERIES_ID  = "series_id"
        const val EXTRA_NAME       = "name"
        const val EXTRA_COVER_URL  = "cover_url"
        const val EXTRA_RATING     = "rating"
        const val EXTRA_PLOT       = "plot"
        const val EXTRA_DIRECTOR   = "director"
        const val EXTRA_CAST       = "cast"
        const val EXTRA_GENRE      = "genre"
        const val EXTRA_RELEASE    = "release_date"

        // Episode grid columns
        private const val EP_COLS = 4
    }

    private enum class Zone { INFO, SEASONS, EPISODES }
    private enum class BtnFocus { PLAY, FAV }

    private var zone      = Zone.INFO
    private var btnFocus  = BtnFocus.PLAY
    private var epIdx     = 0
    private var lastDpadEventAt = 0L

    private var seriesId  = ""
    private var name      = ""
    private var coverUrl  = ""
    private var rating    = 0.0
    private var isFav     = false

    // DataEngine for SQLite-backed favorites — same source the grid reads
    private lateinit var dataEngine: DataEngine
    private var isSpanish = false

    private var episodesBySeason = mapOf<Int, List<EpisodeItem>>()
    private var sortedSeasons    = listOf<Int>()
    private var currentSeason    = 1

    // Views
    private lateinit var posterImg:    ImageView
    private lateinit var bgImg:        ImageView
    private lateinit var titleTv:      TextView
    private lateinit var directorRow:  View
    private lateinit var directorTv:   TextView
    private lateinit var dateRow:      View
    private lateinit var dateTv:       TextView
    private lateinit var genreRow:     View
    private lateinit var genreTv:      TextView
    private lateinit var castRow:      View
    private lateinit var castTv:       TextView
    private lateinit var ratingBadge:  TextView
    private lateinit var ratingStarRow: View
    private lateinit var tvRatingStar:  TextView
    private lateinit var plotSection:  View
    private lateinit var plotTv:       TextView
    private lateinit var playBtn:      View
    private lateinit var favBtn:       View
    private lateinit var playLabel:    TextView
    private lateinit var favLabel:     TextView
    private lateinit var favIcon:      ImageView
    private lateinit var seasonStrip:  LinearLayout
    private lateinit var seasonScrollView: HorizontalScrollView
    private lateinit var epRecycler:   RecyclerView
    private lateinit var loadingBar:   ProgressBar
    private lateinit var seasonSection: View
    private lateinit var epAdapter:    EpisodeAdapter
    private lateinit var playIcon:     ImageView
    private lateinit var contentScrollView: ScrollView

    override fun onCreate(savedInstanceState: Bundle?) {
        instance = this
        super.onCreate(savedInstanceState)
        // Apply fade-in transition animation
        overridePendingTransition(R.anim.activity_fade_in, R.anim.activity_fade_out)
        setContentView(R.layout.activity_series_detail)
        dataEngine = com.streamztv.app.MainActivity.instance?.let {
            it.getDataEngine()
        } ?: com.streamztv.app.DataEngine(applicationContext)
        isSpanish = NativePrefHelper.getAppLanguage(this) == "Spanish"
        bindViews()
        readExtras()
        populateBasicInfo()
        loadEpisodes()
        
        playLabel.text = if (isSpanish) "REPRODUCIR" else "PLAY"
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }



    private fun bindViews() {
        posterImg    = findViewById(R.id.poster_image)
        bgImg        = findViewById(R.id.bg_image)
        titleTv      = findViewById(R.id.detail_title)
        directorRow  = findViewById(R.id.row_director)
        directorTv   = findViewById(R.id.tv_director)
        dateRow      = findViewById(R.id.row_date)
        dateTv       = findViewById(R.id.tv_date)
        genreRow     = findViewById(R.id.row_genre)
        genreTv      = findViewById(R.id.tv_genre)
        castRow      = findViewById(R.id.row_cast)
        castTv       = findViewById(R.id.tv_cast)
        ratingBadge  = findViewById(R.id.rating_badge)
        ratingStarRow = findViewById(R.id.row_rating_star)
        tvRatingStar = findViewById(R.id.tv_rating_star)
        plotSection  = findViewById(R.id.section_plot)
        plotTv       = findViewById(R.id.tv_plot)
        playBtn      = findViewById(R.id.btn_play)
        favBtn       = findViewById(R.id.btn_fav)
        playLabel    = findViewById(R.id.btn_play_label)
        favLabel     = findViewById(R.id.btn_fav_label)
        favIcon      = findViewById(R.id.btn_fav_icon)
        seasonStrip  = findViewById(R.id.season_strip)
        seasonScrollView = findViewById(R.id.season_scroll_view)
        epRecycler   = findViewById(R.id.ep_recycler)
        loadingBar   = findViewById(R.id.loading_bar)
        seasonSection = findViewById(R.id.season_section)
        playIcon     = findViewById(R.id.btn_play_icon)
        contentScrollView = findViewById(R.id.content_scroll_view)

        epAdapter = EpisodeAdapter(
            onFocus = { _, pos -> epIdx = pos; epAdapter.setFocused(pos) },
            onOpen  = { ep, _ -> playEpisode(ep) }
        )

        epRecycler.apply {
            layoutManager = GridLayoutManager(this@SeriesDetailActivity, EP_COLS)
            adapter = epAdapter
            itemAnimator = null
            isNestedScrollingEnabled = false
        }

        // FAV button click (real-time)
        favBtn.setOnClickListener { toggleFav() }
        // PLAY button click
        playBtn.setOnClickListener { playFirstEpisode() }
    }

    private fun readExtras() {
        seriesId  = intent.getStringExtra(EXTRA_SERIES_ID) ?: ""
        name      = intent.getStringExtra(EXTRA_NAME) ?: ""
        coverUrl  = intent.getStringExtra(EXTRA_COVER_URL) ?: ""
        rating    = intent.getDoubleExtra(EXTRA_RATING, 0.0)
        // Read initial favorite state from SQLite (same table the grid reads from)
        lifecycleScope.launch {
            isFav = withContext(Dispatchers.IO) {
                dataEngine.getSeriesFavorites().contains(seriesId)
            }
            refreshButtons()
        }
    }

    private fun populateBasicInfo() {
        titleTv.text = name
        applyRatingBadge(rating)
        showStarRating(rating)
        if (coverUrl.isNotEmpty()) {
            Glide.with(this).load(coverUrl).diskCacheStrategy(DiskCacheStrategy.ALL)
                .override(320, 480).centerCrop().placeholder(R.color.surface2).into(posterImg)
            Glide.with(this).load(coverUrl).diskCacheStrategy(DiskCacheStrategy.ALL)
                .override(800).centerCrop().placeholder(R.color.bg).into(bgImg)
        }
        showRow(directorRow, directorTv, intent.getStringExtra(EXTRA_DIRECTOR) ?: "")
        showRow(dateRow, dateTv, intent.getStringExtra(EXTRA_RELEASE) ?: "")
        showRow(genreRow, genreTv, intent.getStringExtra(EXTRA_GENRE) ?: "")
        showRow(castRow, castTv, intent.getStringExtra(EXTRA_CAST) ?: "")
        val plot = intent.getStringExtra(EXTRA_PLOT) ?: ""
        if (plot.isNotEmpty()) { plotTv.text = plot; plotSection.visibility = View.VISIBLE }
        refreshButtons()
    }

    private fun loadEpisodes() {
        // Ensure buttons are hidden during loading
        playBtn.visibility = View.GONE
        favBtn.visibility = View.GONE
        ratingBadge.visibility = View.GONE
        ratingStarRow.visibility = View.GONE
        seasonSection.visibility = View.GONE
        loadingBar.visibility = View.VISIBLE
        
        lifecycleScope.launch {
            try {
                val resp = ApiService.fetchSeriesInfo(this@SeriesDetailActivity, seriesId)
                val epsMap = resp?.episodes
                if (epsMap != null) {
                    val parsed = mutableMapOf<Int, List<EpisodeItem>>()
                    epsMap.forEach { (seasonStr, epList) ->
                        val s = seasonStr.toIntOrNull() ?: 1
                        parsed[s] = epList.sortedBy { it.episodeNum }
                    }
                    episodesBySeason = parsed.entries.sortedBy { it.key }
                        .associate { it.key to it.value }
                    sortedSeasons  = episodesBySeason.keys.toList()
                    currentSeason  = sortedSeasons.firstOrNull() ?: 1

                    resp.info?.let { info ->
                        showRow(directorRow, directorTv, info.director)
                        showRow(dateRow, dateTv, info.releaseDate)
                        showRow(genreRow, genreTv, info.genre)
                        showRow(castRow, castTv, info.cast)
                        if (info.plot.isNotEmpty()) {
                            plotTv.text = info.plot
                            plotSection.visibility = View.VISIBLE
                        }
                        val r = if (info.rating > 0) info.rating else rating
                        applyRatingBadge(r)
                        showStarRating(r)
                    }
                    buildSeasonStrip()
                    loadEpisodesForSeason(currentSeason)
                    seasonSection.visibility = View.VISIBLE
                }
            } catch (e: Exception) {
                Toast.makeText(this@SeriesDetailActivity,
                    if (isSpanish) "Error cargando episodios" else "Failed to load episodes", Toast.LENGTH_SHORT).show()
            }
            loadingBar.visibility = View.GONE
            // Show buttons after loading completes
            playBtn.visibility = View.VISIBLE
            favBtn.visibility = View.VISIBLE
            // Re-enable buttons after loading
            playBtn.isEnabled = true
            favBtn.isEnabled = true
            if (rating > 0) ratingBadge.visibility = View.VISIBLE
            // Refresh button colors to show enabled state
            refreshButtons()
            // Shift Android focus to Play button to dismiss the default root focus highlight overlay
            playBtn.post { playBtn.requestFocus() }
        }
    }

    private fun buildSeasonStrip() {
        seasonStrip.removeAllViews()
        val inflater = LayoutInflater.from(this)
        val seasStr = if (isSpanish) "Temporada" else "Season"
        sortedSeasons.forEachIndexed { index, season ->
            val chip = inflater.inflate(R.layout.item_season_chip, seasonStrip, false) as TextView
            chip.text = "$seasStr $season"
            chip.tag = season
            chip.isFocusable = true
            chip.isFocusableInTouchMode = true
            chip.isClickable = true
            applyChipStyle(chip, season)
            chip.setOnClickListener { selectSeason(season) }
            chip.setOnFocusChangeListener { _, hasFocus ->
                if (hasFocus && zone != Zone.SEASONS) {
                    zone = Zone.SEASONS
                }
                refreshSeasonStrip()
            }
            seasonStrip.addView(chip)
        }
    }

    private fun applyChipStyle(chip: TextView, season: Int) {
        val isSel = season == currentSeason
        val isFocused = zone == Zone.SEASONS && isSel
        chip.setTextColor(
            ContextCompat.getColor(this, if (isFocused || isSel) R.color.accent else R.color.text_sub)
        )
        chip.setTypeface(
            null,
            if (isFocused || isSel) android.graphics.Typeface.BOLD else android.graphics.Typeface.NORMAL
        )
        chip.setBackgroundResource(when {
            isFocused -> R.drawable.bg_season_focused
            isSel     -> R.drawable.bg_season_selected
            else      -> R.drawable.bg_season_normal
        })
    }

    private fun refreshSeasonStrip() {
        for (i in 0 until seasonStrip.childCount) {
            val chip = seasonStrip.getChildAt(i) as? TextView ?: continue
            val season = chip.tag as? Int ?: continue
            applyChipStyle(chip, season)
        }
        // NOTE: Removed auto-scroll here - it was causing double scroll jank
        // when focus change triggered scroll simultaneously with navigation
        // Manual navigation still scrolls via smoothScrollTo in handleSeasons()
    }

    private fun selectSeason(season: Int) {
        currentSeason = season
        epIdx = 0
        epAdapter.setFocused(-1)
        loadEpisodesForSeason(season)
        refreshSeasonStrip()
        epRecycler.scrollToPosition(0)
    }

    private fun loadEpisodesForSeason(season: Int) {
        // submitList uses DiffUtil internally — no full rebind, no flicker
        epAdapter.submitList(episodesBySeason[season] ?: emptyList())
        epAdapter.setFocused(-1)
    }

    // ── Key navigation (D-pad for Android TV) ───────────────────────────────

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_BACK || event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                finish()
            }
            return true
        }
        val key = event.keyCode
        
        if (event.action == KeyEvent.ACTION_UP) return super.dispatchKeyEvent(event)
        
        if (shouldThrottleKey(key)) return true
        
        // Only process D-pad events through our zone system
        when (zone) {
            Zone.INFO    -> handleInfo(key)
            Zone.SEASONS -> handleSeasons(key)
            Zone.EPISODES -> {
                // Block ScrollView from consuming D-pad when in EPISODES zone
                handleEpisodes(key)
                return true // Consume the event to prevent ScrollView from scrolling
            }
        }
        return true // Consume all D-pad events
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
        if (now - lastDpadEventAt < 50L) return true
        lastDpadEventAt = now
        return false
    }

    private fun handleInfo(key: Int) {
        when (key) {
            KeyEvent.KEYCODE_DPAD_LEFT  -> { btnFocus = BtnFocus.PLAY; refreshButtons() }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { btnFocus = BtnFocus.FAV;  refreshButtons() }
            KeyEvent.KEYCODE_DPAD_DOWN  -> {
                if (sortedSeasons.isNotEmpty()) { zone = Zone.SEASONS; refreshSeasonStrip() }
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                if (btnFocus == BtnFocus.PLAY) playFirstEpisode() else toggleFav()
            }
        }
    }

    private fun handleSeasons(key: Int) {
        val idx = sortedSeasons.indexOf(currentSeason)
        when (key) {
            KeyEvent.KEYCODE_DPAD_UP    -> {
                zone = Zone.INFO
                // Clear focus from season chips
                seasonStrip.clearFocus()
                refreshSeasonStrip()
                refreshButtons()
                // Request focus on Play button when going up from seasons
                btnFocus = BtnFocus.PLAY
                refreshButtons()
                playBtn.requestFocus()
            }
            KeyEvent.KEYCODE_DPAD_DOWN  -> {
                val eps = episodesBySeason[currentSeason] ?: emptyList()
                if (eps.isNotEmpty()) {
                    zone = Zone.EPISODES
                    epIdx = 0
                    epAdapter.setFocused(0)
                    // Scroll RecyclerView internally
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(0, 0)
                    // Request focus on first episode
                    epRecycler.post {
                        val holder = epRecycler.findViewHolderForAdapterPosition(0)
                        holder?.itemView?.requestFocus()
                        // Scroll ScrollView to show episodes section (not top of page)
                        contentScrollView.smoothScrollTo(0, seasonSection.bottom)
                    }
                }
            }
            KeyEvent.KEYCODE_DPAD_LEFT  -> {
                if (idx > 0) {
                    selectSeason(sortedSeasons[idx - 1])
                    // Request focus on the newly selected chip
                    seasonStrip.getChildAt(idx - 1)?.requestFocus()
                }
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (idx < sortedSeasons.size - 1) {
                    selectSeason(sortedSeasons[idx + 1])
                    // Request focus on the newly selected chip
                    seasonStrip.getChildAt(idx + 1)?.requestFocus()
                }
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                val eps = episodesBySeason[currentSeason] ?: emptyList()
                if (eps.isNotEmpty()) {
                    zone = Zone.EPISODES
                    epIdx = 0
                    epAdapter.setFocused(0)
                    // Scroll RecyclerView internally
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(0, 0)
                    // Request focus on first episode
                    epRecycler.post {
                        val holder = epRecycler.findViewHolderForAdapterPosition(0)
                        holder?.itemView?.requestFocus()
                        // Scroll ScrollView to show episodes section
                        contentScrollView.smoothScrollTo(0, seasonSection.bottom)
                    }
                }
            }
        }
    }

    private fun handleEpisodes(key: Int) {
        val eps = episodesBySeason[currentSeason] ?: emptyList()
        when (key) {
            KeyEvent.KEYCODE_DPAD_UP -> {
                val newIdx = epIdx - EP_COLS
                if (newIdx < 0) {
                    // Top row → go back to seasons zone
                    zone = Zone.SEASONS
                    epAdapter.setFocused(-1)
                    // Clear focus from episodes and block RecyclerView from consuming keys
                    epRecycler.clearFocus()
                    refreshSeasonStrip()
                    // Request focus on current season chip
                    val seasonIdx = sortedSeasons.indexOf(currentSeason)
                    seasonStrip.getChildAt(seasonIdx)?.requestFocus()
                } else {
                    epIdx = newIdx
                    epAdapter.setFocused(epIdx)
                    // Only scroll the RecyclerView internally, NOT the parent ScrollView
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(epIdx, 0)
                    requestEpFocus(epIdx)
                }
            }
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                val newIdx = epIdx + EP_COLS
                if (newIdx < eps.size) {
                    epIdx = newIdx
                    epAdapter.setFocused(epIdx)
                    // Only scroll the RecyclerView internally
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(epIdx, 0)
                    requestEpFocus(epIdx)
                }
            }
            KeyEvent.KEYCODE_DPAD_LEFT -> {
                if (epIdx > 0) {
                    epIdx--
                    epAdapter.setFocused(epIdx)
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(epIdx, 0)
                    requestEpFocus(epIdx)
                }
            }
            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (epIdx < eps.size - 1) {
                    epIdx++
                    epAdapter.setFocused(epIdx)
                    (epRecycler.layoutManager as? GridLayoutManager)
                        ?.scrollToPositionWithOffset(epIdx, 0)
                    requestEpFocus(epIdx)
                }
            }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                if (epIdx < eps.size) playEpisode(eps[epIdx])
            }
        }
    }

    private fun requestEpFocus(index: Int) {
        epRecycler.post {
            val holder = epRecycler.findViewHolderForAdapterPosition(index)
            holder?.itemView?.requestFocus()
        }
    }

    private fun scrollEpTo(idx: Int) {
        // Scroll the inner RecyclerView position first (for layout pass)
        (epRecycler.layoutManager as? GridLayoutManager)
            ?.scrollToPositionWithOffset(idx, 0)
        // Then scroll the parent ScrollView so the item row is visible on screen
        epRecycler.post {
            val row       = idx / EP_COLS
            val itemH     = epRecycler.findViewHolderForAdapterPosition(0)
                                ?.itemView?.height ?: 180
            val targetY   = epRecycler.top + (row * itemH) - 80
            contentScrollView.smoothScrollTo(0, targetY.coerceAtLeast(0))
        }
    }

    // ── Button state ─────────────────────────────────────────────────────────

    private fun refreshButtons() {
        val accent   = ContextCompat.getColor(this, R.color.accent)
        val white    = ContextCompat.getColor(this, android.R.color.white)
        val textSub  = ContextCompat.getColor(this, R.color.text_sub)

        val playFocused = btnFocus == BtnFocus.PLAY && zone == Zone.INFO
        if (playFocused) {
            playBtn.setBackgroundResource(R.drawable.bg_btn_play_focused)
            playLabel.setTextColor(accent)
            playIcon.setColorFilter(accent)
        } else {
            playBtn.setBackgroundResource(R.drawable.bg_btn_filled)
            playLabel.setTextColor(white)
            playIcon.setColorFilter(white)
        }

        val favFocused = btnFocus == BtnFocus.FAV && zone == Zone.INFO
        val txtUnfav = if (isSpanish) "QUITAR FAV" else "UNFAVOURITE"
        val txtAddFav = if (isSpanish) "AÑADIR FAV" else "ADD TO FAV"
        favLabel.text = if (isFav) txtUnfav else txtAddFav
        favIcon.setImageResource(if (isFav) R.drawable.ic_favorite else R.drawable.ic_favorite_border)

        when {
            isFav -> {
                favBtn.setBackgroundResource(R.drawable.bg_btn_fav_active)
                favIcon.setColorFilter(white)
                favLabel.setTextColor(white)
            }
            favFocused -> {
                favBtn.setBackgroundResource(R.drawable.bg_btn_outline)
                favIcon.setColorFilter(white)
                favLabel.setTextColor(white)
            }
            else -> {
                favBtn.setBackgroundResource(R.drawable.bg_btn_outline)
                favIcon.setColorFilter(textSub)
                favLabel.setTextColor(textSub)
            }
        }
    }

    // ── Helpers ──────────────────────────────────────────────────────────────

    private fun playFirstEpisode() {
        val eps = episodesBySeason[currentSeason] ?: emptyList()
        if (eps.isNotEmpty()) playEpisode(eps.first())
    }

    private fun playEpisode(ep: EpisodeItem) {
        val eps = episodesBySeason[currentSeason] ?: emptyList()
        val epIndex = eps.indexOfFirst { it.id == ep.id }.coerceAtLeast(0)

        val urls  = ArrayList<String>(eps.size)
        val names = ArrayList<String>(eps.size)
        eps.forEach { e ->
            urls.add(ApiService.buildEpisodeUrl(this, e.id, e.extension))
            names.add("$name S${currentSeason}E${e.episodeNum}")
        }

        val url = if (urls.isNotEmpty() && epIndex < urls.size) urls[epIndex] else ""
        if (url.isEmpty()) return

        startActivity(Intent(this, PlayerActivity::class.java).apply {
            putExtra(PlayerActivity.EXTRA_STREAM_URL, url)
            putExtra(PlayerActivity.EXTRA_TITLE, "$name S${currentSeason}E${ep.episodeNum}")
            putExtra(PlayerActivity.EXTRA_IS_LIVE, false)
            putExtra(PlayerActivity.EXTRA_CONTENT_TYPE, "series")
            putStringArrayListExtra(PlayerActivity.EXTRA_ITEM_LIST, urls)
            putStringArrayListExtra(PlayerActivity.EXTRA_ITEM_NAMES, names)
            putExtra(PlayerActivity.EXTRA_CURRENT_INDEX, epIndex)
        })
    }

    private fun toggleFav() {
        lifecycleScope.launch {
            isFav = withContext(Dispatchers.IO) {
                dataEngine.toggleSeriesFavorite(seriesId)
            }
            refreshButtons()
        }
    }

    private fun showRow(row: View, tv: TextView, value: String) {
        val cleanValue = value.trim()
        if (cleanValue.isNotEmpty() && cleanValue.equals("null", ignoreCase = true).not()) {
            tv.text = cleanValue; row.visibility = View.VISIBLE
        }
    }

    private fun showStarRating(r: Double) {
        if (r > 0) {
            tvRatingStar.text = r.let {
                if (it == it.toLong().toDouble()) it.toLong().toString()
                else String.format("%.1f", it)
            }
            ratingStarRow.visibility = View.VISIBLE
        }
    }

    private fun applyRatingBadge(r: Double) {
        if (r > 0) {
            ratingBadge.visibility = View.VISIBLE
            ratingBadge.text = String.format("★ %.1f", r)
            val bg = when { r >= 8.0 -> 0xFF27AE60.toInt(); r >= 6.0 -> 0xFFE67E22.toInt(); else -> 0xFFE53935.toInt() }
            val shape = android.graphics.drawable.GradientDrawable()
            shape.shape = android.graphics.drawable.GradientDrawable.RECTANGLE
            shape.cornerRadius = 8f
            shape.setColor(bg)
            ratingBadge.background = shape
        } else ratingBadge.visibility = View.GONE
    }
}