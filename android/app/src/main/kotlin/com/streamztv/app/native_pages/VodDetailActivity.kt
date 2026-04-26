package com.streamztv.app.native_pages

import android.content.Intent
import android.os.Bundle
import android.view.KeyEvent
import android.view.View
import android.widget.ImageView
import android.widget.ProgressBar
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.lifecycle.lifecycleScope
import com.bumptech.glide.Glide
import com.bumptech.glide.load.engine.DiskCacheStrategy
import com.streamztv.app.DataEngine
import com.streamztv.app.R
import com.streamztv.app.native_pages.ApiService
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class VodDetailActivity : AppCompatActivity() {

    companion object {
        var instance: VodDetailActivity? = null
        const val EXTRA_STREAM_ID = "stream_id"
        const val EXTRA_NAME      = "name"
        const val EXTRA_COVER_URL = "cover_url"
        const val EXTRA_RATING    = "rating"
        const val EXTRA_CATEGORY  = "category"
        const val EXTRA_EXTENSION = "extension"
    }

    private var btnFocus  = 0   // 0 = PLAY, 1 = FAV
    private var lastDpadEventAt = 0L
    private var streamId  = ""
    private var name      = ""
    private var coverUrl  = ""
    private var rating    = 0.0
    private var extension = "mp4"
    private var isFav     = false
    private var isSpanish = false

    // DataEngine instance for SQLite-backed favorites (shared source of truth with the grid)
    private lateinit var dataEngine: DataEngine

    private lateinit var posterImg:       ImageView
    private lateinit var bgImg:           ImageView
    private lateinit var titleTv:         TextView
    private lateinit var directorRow:     View
    private lateinit var directorTv:      TextView
    private lateinit var dateRow:         View
    private lateinit var dateTv:          TextView
    private lateinit var durationRow:     View
    private lateinit var durationTv:      TextView
    private lateinit var genreRow:        View
    private lateinit var genreTv:         TextView
    private lateinit var castRow:         View
    private lateinit var castTv:          TextView
    private lateinit var ratingBadge:     TextView
    private lateinit var ratingStarRow:   View
    private lateinit var tvRatingDisplay: TextView
    private lateinit var plotTv:          TextView
    private lateinit var plotSection:     View
    private lateinit var playBtn:         View
    private lateinit var favBtn:          View
    private lateinit var playLabel:       TextView
    private lateinit var favLabel:        TextView
    private lateinit var favIcon:         ImageView
    private lateinit var loadingBar:      ProgressBar
    private lateinit var playIcon:        ImageView

    override fun onCreate(savedInstanceState: Bundle?) {
        instance = this
        super.onCreate(savedInstanceState)
        // Apply fade-in transition animation
        overridePendingTransition(R.anim.activity_fade_in, R.anim.activity_fade_out)
        setContentView(R.layout.activity_vod_detail)
        // Reuse the singleton DataEngine from MainActivity — avoids second SQLiteOpenHelper
        // connection which can cause SQLiteDatabaseLockedException and file-descriptor leaks.
        dataEngine = com.streamztv.app.MainActivity.instance?.let {
            it.getDataEngine()
        } ?: com.streamztv.app.DataEngine(applicationContext)
        isSpanish = NativePrefHelper.getAppLanguage(this) == "Spanish"
        bindViews()
        readExtras()
        populateBasicInfo()
        loadFullInfo()
        
        playLabel.text = if (isSpanish) "REPRODUCIR" else "PLAY"
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
    }

    private fun bindViews() {
        posterImg       = findViewById(R.id.poster_image)
        bgImg           = findViewById(R.id.bg_image)
        titleTv         = findViewById(R.id.detail_title)
        directorRow     = findViewById(R.id.row_director)
        directorTv      = findViewById(R.id.tv_director)
        dateRow         = findViewById(R.id.row_date)
        dateTv          = findViewById(R.id.tv_date)
        durationRow     = findViewById(R.id.row_duration)
        durationTv      = findViewById(R.id.tv_duration)
        genreRow        = findViewById(R.id.row_genre)
        genreTv         = findViewById(R.id.tv_genre)
        castRow         = findViewById(R.id.row_cast)
        castTv          = findViewById(R.id.tv_cast)
        ratingBadge     = findViewById(R.id.rating_badge)
        ratingStarRow   = findViewById(R.id.row_rating_display)
        tvRatingDisplay = findViewById(R.id.tv_rating_display)
        plotTv          = findViewById(R.id.tv_plot)
        plotSection     = findViewById(R.id.section_plot)
        playBtn         = findViewById(R.id.btn_play)
        favBtn          = findViewById(R.id.btn_fav)
        playLabel       = findViewById(R.id.btn_play_label)
        favLabel        = findViewById(R.id.btn_fav_label)
        favIcon         = findViewById(R.id.btn_fav_icon)
        loadingBar      = findViewById(R.id.loading_bar)
        playIcon        = findViewById(R.id.btn_play_icon)

        // Wire click listeners
        playBtn.setOnClickListener { playMovie() }
        favBtn.setOnClickListener  { toggleFav()  }
    }

    private fun readExtras() {
        streamId  = intent.getStringExtra(EXTRA_STREAM_ID) ?: ""
        name      = intent.getStringExtra(EXTRA_NAME) ?: ""
        coverUrl  = intent.getStringExtra(EXTRA_COVER_URL) ?: ""
        rating    = intent.getDoubleExtra(EXTRA_RATING, 0.0)
        extension = intent.getStringExtra(EXTRA_EXTENSION) ?: "mp4"
        // Read initial favorite state from SQLite (same table the grid reads from)
        lifecycleScope.launch {
            isFav = withContext(Dispatchers.IO) {
                dataEngine.getVodFavorites().contains(streamId)
            }
            refreshButtons()
        }
    }

    private fun populateBasicInfo() {
        titleTv.text = name
        applyRatingBadge(rating)
        showStarRating(rating)
        loadImages(coverUrl)
        refreshButtons()
    }

    private fun applyRatingBadge(r: Double) {
        if (r > 0) {
            ratingBadge.visibility = View.VISIBLE
            ratingBadge.text = String.format("★ %.1f", r)
            val shape = android.graphics.drawable.GradientDrawable()
            shape.shape = android.graphics.drawable.GradientDrawable.RECTANGLE
            shape.cornerRadius = 8f
            shape.setColor(ratingColor(r))
            ratingBadge.background = shape
        } else {
            ratingBadge.visibility = View.GONE
        }
    }

    private fun showStarRating(r: Double) {
        if (r > 0) {
            tvRatingDisplay.text = r.let {
                if (it == it.toLong().toDouble()) it.toLong().toString()
                else String.format("%.1f", it)
            }
            ratingStarRow.visibility = View.VISIBLE
        }
    }

    private fun loadImages(url: String) {
        if (url.isEmpty()) return
        Glide.with(this).load(url).diskCacheStrategy(DiskCacheStrategy.ALL)
            .override(400, 600).centerCrop().placeholder(R.color.surface2).into(posterImg)
        Glide.with(this).load(url).diskCacheStrategy(DiskCacheStrategy.ALL)
            .override(800).centerCrop().placeholder(R.color.bg).into(bgImg)
    }

    private fun loadFullInfo() {
        // Ensure buttons are hidden during loading
        playBtn.visibility = View.GONE
        favBtn.visibility = View.GONE
        ratingBadge.visibility = View.GONE
        ratingStarRow.visibility = View.GONE
        loadingBar.visibility = View.VISIBLE
        
        lifecycleScope.launch {
            try {
                val resp = ApiService.fetchVodInfo(this@VodDetailActivity, streamId)
                resp?.info?.let { info ->
                    showRow(directorRow, directorTv, info.director)
                    showRow(dateRow, dateTv, info.releaseDate)
                    showRow(genreRow, genreTv, info.genre)
                    showRow(castRow, castTv, info.cast)
                    if (info.durationSecs > 0) {
                        val h = info.durationSecs / 3600
                        val m = (info.durationSecs % 3600) / 60
                        showRow(durationRow, durationTv, if (h > 0) "${h}h ${m}m" else "${m}m")
                    } else if (info.duration.isNotEmpty()) {
                        showRow(durationRow, durationTv, info.duration)
                    }
                    if (info.rating > 0) {
                        applyRatingBadge(info.rating)
                        showStarRating(info.rating)
                    }
                    if (info.plot.isNotEmpty()) {
                        plotTv.text = info.plot
                        plotSection.visibility = View.VISIBLE
                    }
                    if (info.coverUrl.isNotEmpty() && coverUrl.isEmpty()) {
                        loadImages(info.coverUrl)
                    }
                }
            } catch (_: Exception) { }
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

    // ── D-pad navigation ─────────────────────────────────────────────────────

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_BACK || event.keyCode == KeyEvent.KEYCODE_ESCAPE) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                finish()
            }
            return true
        }
        if (event.action == KeyEvent.ACTION_UP) return super.dispatchKeyEvent(event)
        if (shouldThrottleKey(event.keyCode)) return true
        
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT  -> { btnFocus = 0; refreshButtons(); return true }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { btnFocus = 1; refreshButtons(); return true }
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                if (btnFocus == 0) playMovie() else toggleFav()
                return true
            }
        }
        return super.dispatchKeyEvent(event)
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

    /**
     * Refreshes button colors based on focus + favorite state.
     *
     * PLAY button:
     *   Focused  → white background, accent-blue text
     *   Normal   → accent-blue background, white text
     *
     * FAV button:
     *   Is fav + focused   → red fill, white icon + "UNFAVOURITE"
     *   Is fav + unfocused → red fill (slightly dim), white icon + "UNFAVOURITE"
     *   Not fav + focused  → white outline, white text + "ADD TO FAV"
     *   Not fav + unfocused → grey outline, grey text + "ADD TO FAV"
     */
    private fun refreshButtons() {
        val accent   = ContextCompat.getColor(this, R.color.accent)
        val white    = ContextCompat.getColor(this, android.R.color.white)
        val textSub  = ContextCompat.getColor(this, R.color.text_sub)
        val red      = 0xFFE53935.toInt()
        val redDim   = 0xCCE53935.toInt()

        // ── PLAY button ──────────────────────────────────────────────────────────
        val playFocused = btnFocus == 0
        if (playFocused) {
            playBtn.setBackgroundResource(R.drawable.bg_btn_play_focused)
            playLabel.setTextColor(accent)
            playIcon.setColorFilter(accent)
        } else {
            playBtn.setBackgroundResource(R.drawable.bg_btn_filled)
            playLabel.setTextColor(white)
            playIcon.setColorFilter(white)
        }

        // ── FAV button ───────────────────────────────────────────────────────
        val favFocused = btnFocus == 1
        val txtUnfav = if (isSpanish) "QUITAR FAV" else "UNFAVOURITE"
        val txtAddFav = if (isSpanish) "AÑADIR FAV" else "ADD TO FAV"
        favLabel.text = if (isFav) txtUnfav else txtAddFav
        favIcon.setImageResource(if (isFav) R.drawable.ic_favorite else R.drawable.ic_favorite_border)

        when {
            isFav -> {
                // Active favorite: red fill regardless of focus
                favBtn.setBackgroundResource(R.drawable.bg_btn_fav_active)
                favIcon.setColorFilter(white)
                favLabel.setTextColor(white)
            }
            favFocused -> {
                // Focused but not favorite: white outline
                favBtn.setBackgroundResource(R.drawable.bg_btn_outline)
                favIcon.setColorFilter(white)
                favLabel.setTextColor(white)
            }
            else -> {
                // Unfocused, not favorite: grey outline
                favBtn.setBackgroundResource(R.drawable.bg_btn_outline)
                favIcon.setColorFilter(textSub)
                favLabel.setTextColor(textSub)
            }
        }
    }

    private fun playMovie() {
        val url = ApiService.buildVodUrl(this, streamId, extension)
        if (url.isEmpty()) return
        startActivity(Intent(this, PlayerActivity::class.java).apply {
            putExtra(PlayerActivity.EXTRA_STREAM_URL, url)
            putExtra(PlayerActivity.EXTRA_TITLE, name)
            putExtra(PlayerActivity.EXTRA_IS_LIVE, false)
            putExtra(PlayerActivity.EXTRA_CONTENT_TYPE, "vod")
            putStringArrayListExtra(PlayerActivity.EXTRA_ITEM_LIST, arrayListOf(url))
            putStringArrayListExtra(PlayerActivity.EXTRA_ITEM_NAMES, arrayListOf(name))
            putExtra(PlayerActivity.EXTRA_CURRENT_INDEX, 0)
        })
    }

    /**
     * Toggles favorite using DataEngine (SQLite vod_favorites table) — the SAME
     * source that VodPlatformView/DataEngine.getVodPage("FAVOURITES") queries.
     * This ensures instant consistency between the detail page and the grid.
     */
    private fun toggleFav() {
        lifecycleScope.launch {
            isFav = withContext(Dispatchers.IO) {
                dataEngine.toggleVodFavorite(streamId)
            }
            refreshButtons()  // immediate UI update on main thread
        }
    }

    private fun showRow(row: View, tv: TextView, value: String) {
        val cleanValue = value.trim()
        if (cleanValue.isNotEmpty() && cleanValue.equals("null", ignoreCase = true).not()) {
            tv.text = cleanValue; row.visibility = View.VISIBLE
        }
    }

    private fun ratingColor(r: Double): Int = when {
        r >= 8.0 -> 0xFF27AE60.toInt()
        r >= 6.0 -> 0xFFE67E22.toInt()
        else     -> 0xFFE53935.toInt()
    }
}