package com.streamztv.app.native_pages

import android.app.ActivityManager
import android.content.Context
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.KeyEvent
import android.view.View
import android.widget.ImageView
import java.lang.ref.WeakReference
import android.widget.ProgressBar
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast
import androidx.appcompat.app.AppCompatActivity
import androidx.lifecycle.lifecycleScope
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.exoplayer.DefaultLoadControl
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import androidx.media3.ui.PlayerView
import com.streamztv.app.MainActivity
import com.streamztv.app.R
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

class PlayerActivity : AppCompatActivity() {

    companion object {
        const val EXTRA_STREAM_URL    = "streamUrl"
        const val EXTRA_TITLE         = "title"
        const val EXTRA_IS_LIVE       = "isLive"
        const val EXTRA_CONTENT_TYPE  = "contentType"   // "live" | "vod" | "series"
        const val EXTRA_ITEM_LIST     = "itemList"      // ArrayList<String> — URLs in order
        const val EXTRA_ITEM_NAMES    = "itemNames"     // ArrayList<String> — display names
        const val EXTRA_CURRENT_INDEX = "currentIndex"  // Int
        private const val TAG = "PlayerActivity"

        /** Weak reference so GC can collect the Activity once it's destroyed. */
        private var instanceRef: WeakReference<PlayerActivity>? = null
        var instance: PlayerActivity?
            get() = instanceRef?.get()
            set(value) { instanceRef = if (value != null) WeakReference(value) else null }
    }

    // ─── Player ────────────────────────────────────────────────────────────────
    private var player: ExoPlayer? = null
    private lateinit var playerView: PlayerView

    // ─── UI ────────────────────────────────────────────────────────────────────
    private lateinit var loadingIndicator: ProgressBar
    private lateinit var errorText:        TextView
    private lateinit var seekOverlay:      TextView
    private lateinit var topBar:           View
    private lateinit var tvTitle:          TextView
    private lateinit var liveBadge:        TextView
    private lateinit var controlsBar:      View
    private lateinit var seekbarRow:       View
    private lateinit var seekBar:          SeekBar
    private lateinit var tvCurrentTime:    TextView
    private lateinit var tvDuration:       TextView
    private lateinit var btnPlayPause:     ImageView
    private lateinit var tvControlsTitle:  TextView

    // ─── State ─────────────────────────────────────────────────────────────────
    private var streamUrl:    String  = ""
    private var title:        String  = ""
    private var isLive:       Boolean = true
    private var contentType:  String  = "live"
    private var itemList:     ArrayList<String> = arrayListOf()
    private var itemNames:    ArrayList<String> = arrayListOf()
    private var currentIndex: Int     = 0

    private var currentMediaItem: MediaItem? = null
    private var retryCount = 0

    // ─── Stuck detector ────────────────────────────────────────────────────────
    private val handler = Handler(Looper.getMainLooper())
    private var lastPosition  = -1L
    private var stuckSeconds  = 0

    // ─── Controls auto-hide ────────────────────────────────────────────────────
    private var controlsVisible = false
    private val hideControlsRunnable = Runnable { hideControls() }
    private val CONTROLS_TIMEOUT_MS = 3000L

    // ─── Background release ────────────────────────────────────────────────────
    private var backgroundTimer: Job? = null

    // ─── D-pad throttle ────────────────────────────────────────────────────────
    private var lastDpadEventAt = 0L

    // ─── Fast-forward hold ─────────────────────────────────────────────────────
    private var holdRunnable: Runnable? = null
    private var holdSpeed = 1

    // ─── Seekbar progress update ───────────────────────────────────────────────
    private val seekUpdateRunnable = object : Runnable {
        override fun run() {
            updateSeekBar()
            handler.postDelayed(this, 500)
        }
    }

    // ─── Channel switch throttle ───────────────────────────────────────────────
    @Volatile private var channelSwitchInFlight = false

    // ══════════════════════════════════════════════════════════════════════════
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        instance = this
        setContentView(R.layout.activity_player)
        bindViews()
        parseIntent()
        initializePlayer()
    }

    override fun onNewIntent(intent: android.content.Intent?) {
        super.onNewIntent(intent)
        setIntent(intent)
        parseIntent()
        reloadStream()
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun bindViews() {
        playerView       = findViewById(R.id.player_view)
        loadingIndicator = findViewById(R.id.loading_indicator)
        errorText        = findViewById(R.id.error_text)
        seekOverlay      = findViewById(R.id.seek_overlay)
        topBar           = findViewById(R.id.top_bar)
        tvTitle          = findViewById(R.id.tv_title)
        liveBadge        = findViewById(R.id.live_badge)
        controlsBar      = findViewById(R.id.controls_bar)
        seekbarRow       = findViewById(R.id.seekbar_row)
        seekBar          = findViewById(R.id.seek_bar)
        tvCurrentTime    = findViewById(R.id.tv_current_time)
        tvDuration       = findViewById(R.id.tv_duration)
        btnPlayPause     = findViewById(R.id.btn_play_pause)
        tvControlsTitle  = findViewById(R.id.tv_controls_title)

        seekBar.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(sb: SeekBar?, progress: Int, fromUser: Boolean) {
                if (!fromUser) return
                val p = player ?: return
                val duration = p.duration
                if (duration > 0) {
                    val target = (duration * progress / 1000L)
                    p.seekTo(target)
                }
            }
            override fun onStartTrackingTouch(sb: SeekBar?) {}
            override fun onStopTrackingTouch(sb: SeekBar?) {}
        })
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun parseIntent() {
        streamUrl    = intent?.getStringExtra(EXTRA_STREAM_URL)    ?: ""
        title        = intent?.getStringExtra(EXTRA_TITLE)         ?: ""
        isLive       = intent?.getBooleanExtra(EXTRA_IS_LIVE, true) ?: true
        contentType  = intent?.getStringExtra(EXTRA_CONTENT_TYPE)  ?: if (isLive) "live" else "vod"
        itemList     = intent?.getStringArrayListExtra(EXTRA_ITEM_LIST)  ?: arrayListOf()
        itemNames    = intent?.getStringArrayListExtra(EXTRA_ITEM_NAMES) ?: arrayListOf()
        currentIndex = intent?.getIntExtra(EXTRA_CURRENT_INDEX, 0) ?: 0

        // Ensure itemList always contains at least the current item
        if (itemList.isEmpty() && streamUrl.isNotEmpty()) {
            itemList.add(streamUrl)
            itemNames.add(title)
            currentIndex = 0
        }

        Log.d(TAG, "parseIntent: url=$streamUrl isLive=$isLive contentType=$contentType idx=$currentIndex list=${itemList.size}")
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun isLowEndDevice(): Boolean {
        val memInfo = ActivityManager.MemoryInfo()
        (getSystemService(ACTIVITY_SERVICE) as ActivityManager).getMemoryInfo(memInfo)
        return memInfo.totalMem <= 2L * 1024 * 1024 * 1024
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun initializePlayer() {
        val lowEnd      = isLowEndDevice()
        val maxW        = if (lowEnd) 1280 else 1920
        val maxH        = if (lowEnd) 720  else 1080
        val maxBitrate  = if (lowEnd) 2_500_000 else 5_000_000

        Log.d(TAG, "initializePlayer: lowEnd=$lowEnd maxW=$maxW maxH=$maxH maxBitrate=$maxBitrate")

        val loadControl = DefaultLoadControl.Builder()
            .setBufferDurationsMs(
                10_000,   // min buffer
                35_000,   // max buffer
                1_500,    // playback start threshold
                2_500     // rebuffer start threshold
            ).build()

        val renderersFactory = DefaultRenderersFactory(this).apply {
            setEnableDecoderFallback(true)
            setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON)
        }

        val trackSelector = DefaultTrackSelector(this).apply {
            setParameters(
                buildUponParameters()
                    .setMaxVideoSize(maxW, maxH)
                    .setMaxVideoBitrate(maxBitrate)
                    .setForceLowestBitrate(false)
                    .setAllowVideoMixedMimeTypeAdaptiveness(true)
            )
        }

        player = ExoPlayer.Builder(this, renderersFactory)
            .setLoadControl(loadControl)
            .setTrackSelector(trackSelector)
            .build()
            .also { exo ->
                playerView.player = exo
                exo.addListener(playerListener)
            }

        applyInfoBarForCurrentItem()
        playVideo()
        startStuckDetector()
    }

    // ══════════════════════════════════════════════════════════════════════════
    private val playerListener = object : Player.Listener {
        override fun onPlaybackStateChanged(playbackState: Int) {
            when (playbackState) {
                Player.STATE_BUFFERING -> {
                    loadingIndicator.visibility = View.VISIBLE
                    errorText.visibility = View.GONE
                }
                Player.STATE_READY -> {
                    loadingIndicator.visibility = View.GONE
                    errorText.visibility = View.GONE
                    retryCount = 0
                    stuckSeconds = 0
                    updatePlayPauseIcon()
                    if (!isLive) {
                        // Remove any existing copy first — prevents duplicate runnables
                        // accumulating on STATE_BUFFERING → STATE_READY transitions
                        handler.removeCallbacks(seekUpdateRunnable)
                        handler.post(seekUpdateRunnable)
                    }
                }
                Player.STATE_ENDED -> {
                    loadingIndicator.visibility = View.GONE
                    updatePlayPauseIcon()
                }
                Player.STATE_IDLE -> {
                    loadingIndicator.visibility = View.GONE
                }
            }
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            updatePlayPauseIcon()
        }

        override fun onPlayerError(error: PlaybackException) {
            Log.e(TAG, "onPlayerError: ${error.errorCodeName} — ${error.message}")
            loadingIndicator.visibility = View.GONE
            if (retryCount < 2) {
                retryCount++
                Log.d(TAG, "Retrying playback in 1.5s (attempt $retryCount)")
                handler.postDelayed({
                    player?.prepare()
                    player?.play()
                }, 1500)
            } else {
                errorText.text = "Channel unavailable, please try again"
                errorText.visibility = View.VISIBLE
                showControls()
            }
        }
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun playVideo() {
        val url = if (itemList.isNotEmpty() && currentIndex < itemList.size) {
            itemList[currentIndex]
        } else {
            streamUrl
        }
        if (url.isEmpty()) {
            Log.e(TAG, "playVideo: URL is empty, aborting.")
            errorText.text = "No stream URL provided."
            errorText.visibility = View.VISIBLE
            return
        }
        Log.d(TAG, "playVideo: $url")
        loadingIndicator.visibility = View.VISIBLE
        errorText.visibility = View.GONE
        retryCount = 0
        stuckSeconds = 0

        val mediaItem = MediaItem.fromUri(url)
        currentMediaItem = mediaItem
        player?.setMediaItem(mediaItem)
        player?.prepare()
        player?.playWhenReady = true
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun reloadStream() {
        val mi = currentMediaItem ?: return
        Log.d(TAG, "reloadStream")
        stuckSeconds = 0
        player?.stop()
        player?.setMediaItem(mi)
        player?.prepare()
        player?.play()
        loadingIndicator.visibility = View.VISIBLE
        errorText.visibility = View.GONE
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun applyInfoBarForCurrentItem() {
        val displayTitle = if (itemNames.isNotEmpty() && currentIndex < itemNames.size) {
            itemNames[currentIndex]
        } else {
            title
        }
        // Only show title in controls bar (bottom), not in top bar
        tvControlsTitle.text = displayTitle
        liveBadge.visibility = if (isLive) View.VISIBLE else View.GONE
        seekbarRow.visibility = if (isLive) View.GONE else View.VISIBLE
        showControls()
    }

    // ══════════════════════════════════════════════════════════════════════════
    // Stuck-buffering detector: checks position AND state every second
    private val stuckDetectorRunnable = object : Runnable {
        override fun run() {
            val p = player
            if (p != null) {
                val isBuffering     = p.playbackState == Player.STATE_BUFFERING
                val currentPosition = p.currentPosition
                val positionStuck   = currentPosition == lastPosition && p.isPlaying

                if (isBuffering || positionStuck) {
                    stuckSeconds++
                    Log.d(TAG, "Stuck detector: stuckSeconds=$stuckSeconds isBuffering=$isBuffering posStuck=$positionStuck")
                    if (stuckSeconds >= 15) {
                        stuckSeconds = 0
                        Log.w(TAG, "Stream stuck for 15s — force-reloading")
                        reloadStream()
                    }
                } else {
                    stuckSeconds = 0
                }
                lastPosition = currentPosition
            }
            handler.postDelayed(this, 1000)
        }
    }

    private fun startStuckDetector() {
        handler.postDelayed(stuckDetectorRunnable, 1000)
    }

    // ══════════════════════════════════════════════════════════════════════════
    // Controls visibility
    private fun showControls() {
        topBar.visibility     = View.VISIBLE
        controlsBar.visibility = View.VISIBLE
        controlsVisible = true
        handler.removeCallbacks(hideControlsRunnable)
        handler.postDelayed(hideControlsRunnable, CONTROLS_TIMEOUT_MS)
    }

    private fun hideControls() {
        topBar.visibility     = View.GONE
        controlsBar.visibility = View.GONE
        controlsVisible = false
    }

    private fun toggleControls() {
        if (controlsVisible) hideControls() else showControls()
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun updatePlayPauseIcon() {
        val isPlaying = player?.isPlaying == true
        btnPlayPause.setImageResource(
            if (isPlaying) android.R.drawable.ic_media_pause
            else           android.R.drawable.ic_media_play
        )
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun updateSeekBar() {
        val p = player ?: return
        val duration = p.duration
        val position = p.currentPosition
        if (duration > 0 && !isLive) {
            seekBar.progress = ((position * 1000L) / duration).toInt()
            tvCurrentTime.text = formatMs(position)
            tvDuration.text    = formatMs(duration)
        }
    }

    private fun formatMs(ms: Long): String {
        val totalSec = ms / 1000
        val h = totalSec / 3600
        val m = (totalSec % 3600) / 60
        val s = totalSec % 60
        return if (h > 0) String.format("%d:%02d:%02d", h, m, s)
        else               String.format("%d:%02d", m, s)
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun showSeekOverlay(text: String) {
        seekOverlay.text = text
        seekOverlay.visibility = View.VISIBLE
        handler.removeCallbacks(hideSeekOverlayRunnable)
        handler.postDelayed(hideSeekOverlayRunnable, 800)
    }

    private val hideSeekOverlayRunnable = Runnable {
        seekOverlay.visibility = View.GONE
    }

    // ══════════════════════════════════════════════════════════════════════════
    // Navigate to another item in the list (for VOD/Series UP/DOWN or Live TV channel switch)
    private fun navigateToIndex(newIndex: Int) {
        if (itemList.isEmpty()) return
        val clamped = newIndex.coerceIn(0, itemList.size - 1)
        if (clamped == currentIndex) return
        currentIndex = clamped
        streamUrl = itemList[currentIndex]
        title     = if (itemNames.size > currentIndex) itemNames[currentIndex] else ""
        applyInfoBarForCurrentItem()
        retryCount   = 0
        stuckSeconds = 0
        lastPosition = -1
        val url = itemList[currentIndex]
        val mediaItem = MediaItem.fromUri(url)
        currentMediaItem = mediaItem
        loadingIndicator.visibility = View.VISIBLE
        errorText.visibility = View.GONE
        player?.stop()
        player?.setMediaItem(mediaItem)
        player?.prepare()
        player?.play()
        Log.d(TAG, "navigateToIndex: idx=$currentIndex url=$url")
    }

    // ══════════════════════════════════════════════════════════════════════════
    private fun requestChannelSwitch(method: String) {
        if (channelSwitchInFlight) return
        channelSwitchInFlight = true
        MainActivity.methodChannel?.invokeMethod(method, null, object : io.flutter.plugin.common.MethodChannel.Result {
            override fun success(result: Any?) { channelSwitchInFlight = false }
            override fun error(code: String, msg: String?, details: Any?) { channelSwitchInFlight = false }
            override fun notImplemented() { channelSwitchInFlight = false }
        }) ?: run { channelSwitchInFlight = false }
    }

    // ══════════════════════════════════════════════════════════════════════════
    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if (event == null) return super.onKeyDown(keyCode, event)

        // Always show controls on any key press
        showControls()

        if (shouldThrottleKey(keyCode)) return true

        when (keyCode) {
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> {
                finish()
                return true
            }

            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER -> {
                if (errorText.visibility == View.VISIBLE) {
                    errorText.visibility = View.GONE
                    retryCount = 0
                    reloadStream()
                } else {
                    togglePlayPause()
                }
                return true
            }

            KeyEvent.KEYCODE_DPAD_LEFT -> {
                if (!isLive) {
                    handleHoldOrSingleSeek(-5_000L, "◀ 5s")
                }
                return true
            }

            KeyEvent.KEYCODE_DPAD_RIGHT -> {
                if (!isLive) {
                    handleHoldOrSingleSeek(+5_000L, "+5s ▶")
                }
                return true
            }

            KeyEvent.KEYCODE_DPAD_UP -> {
                when (contentType) {
                    "live" -> requestChannelSwitch("channelUp")
                    "vod", "series" -> {
                        if (currentIndex > 0) navigateToIndex(currentIndex - 1)
                    }
                }
                return true
            }

            KeyEvent.KEYCODE_DPAD_DOWN -> {
                when (contentType) {
                    "live" -> requestChannelSwitch("channelDown")
                    "vod", "series" -> {
                        if (currentIndex < itemList.size - 1) navigateToIndex(currentIndex + 1)
                    }
                }
                return true
            }
        }
        return super.onKeyDown(keyCode, event)
    }

    override fun onKeyLongPress(keyCode: Int, event: KeyEvent?): Boolean {
        if (isLive) return super.onKeyLongPress(keyCode, event)
        when (keyCode) {
            KeyEvent.KEYCODE_DPAD_LEFT  -> { startHoldSeek(backward = true);  return true }
            KeyEvent.KEYCODE_DPAD_RIGHT -> { startHoldSeek(backward = false); return true }
        }
        return super.onKeyLongPress(keyCode, event)
    }

    override fun onKeyUp(keyCode: Int, event: KeyEvent?): Boolean {
        if (keyCode == KeyEvent.KEYCODE_DPAD_LEFT || keyCode == KeyEvent.KEYCODE_DPAD_RIGHT) {
            stopHoldSeek()
        }
        return super.onKeyUp(keyCode, event)
    }

    // ── Single-press seek ─────────────────────────────────────────────────────
    private fun handleHoldOrSingleSeek(deltaMs: Long, label: String) {
        val p = player ?: return
        val newPos = (p.currentPosition + deltaMs).coerceAtLeast(0L)
        p.seekTo(newPos)
        showSeekOverlay(label)
    }

    // ── Hold seek with accelerating speed ─────────────────────────────────────
    private fun startHoldSeek(backward: Boolean) {
        holdSpeed = 1
        holdRunnable = object : Runnable {
            override fun run() {
                val p = player ?: return
                val delta = if (backward) -(5_000L * holdSpeed) else (5_000L * holdSpeed)
                val newPos = (p.currentPosition + delta).coerceAtLeast(0L)
                p.seekTo(newPos)
                val label = if (backward) "◀◀ ${holdSpeed * 5}s" else "▶▶ ${holdSpeed * 5}s"
                showSeekOverlay(label)
                holdSpeed = (holdSpeed + 1).coerceAtMost(8)
                handler.postDelayed(this, 400)
            }
        }
        handler.post(holdRunnable!!)
    }

    private fun stopHoldSeek() {
        holdRunnable?.let { handler.removeCallbacks(it) }
        holdRunnable = null
        holdSpeed = 1
    }

    // ── Play / Pause toggle ───────────────────────────────────────────────────
    private fun togglePlayPause() {
        val p = player ?: return
        if (isLive && !p.isPlaying) {
            // Resume live: seek to live edge first
            try {
                p.seekToDefaultPosition()
                p.play()
            } catch (e: Exception) {
                Toast.makeText(this, "Live stream cannot be paused", Toast.LENGTH_SHORT).show()
            }
        } else if (p.isPlaying) {
            if (isLive) {
                try {
                    p.pause()
                } catch (e: Exception) {
                    Toast.makeText(this, "Live stream cannot be paused", Toast.LENGTH_SHORT).show()
                }
            } else {
                p.pause()
            }
        } else {
            p.play()
        }
        updatePlayPauseIcon()
    }

    // ══════════════════════════════════════════════════════════════════════════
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
        if (now - lastDpadEventAt < 80L) return true
        lastDpadEventAt = now
        return false
    }

    // ══════════════════════════════════════════════════════════════════════════
    override fun onPause() {
        super.onPause()
        player?.pause()
        // Release after 30s in background
        backgroundTimer = lifecycleScope.launch {
            delay(30_000)
            Log.d(TAG, "30s in background — releasing player")
            player?.stop()
            player?.release()
            player = null
        }
    }

    override fun onResume() {
        super.onResume()
        backgroundTimer?.cancel()
        backgroundTimer = null
        val p = player
        if (p == null) {
            Log.d(TAG, "onResume: player was released — reinitializing")
            reinitializePlayer()
        } else {
            if (isLive) {
                try { p.seekToDefaultPosition() } catch (_: Exception) {}
            }
            p.play()
        }
    }

    private fun reinitializePlayer() {
        initializePlayer()
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        super.onDestroy()
        backgroundTimer?.cancel()
        handler.removeCallbacks(stuckDetectorRunnable)
        handler.removeCallbacks(seekUpdateRunnable)
        handler.removeCallbacks(hideControlsRunnable)
        handler.removeCallbacks(hideSeekOverlayRunnable)
        holdRunnable?.let { handler.removeCallbacks(it) }
        player?.stop()
        player?.release()
        player = null
    }

    /**
     * Switch to a new stream URL without creating a new Activity.
     * Called by MainActivity when Flutter sends a 'switchStream' method channel call.
     * Safe to call from any thread — marshals to main thread internally.
     */
    fun switchStream(url: String, name: String) {
        runOnUiThread {
            if (isFinishing || isDestroyed) return@runOnUiThread
            Log.d(TAG, "switchStream: $url")
            streamUrl = url
            title     = name
            // Update the list slot so UP/DOWN still works properly
            if (itemList.isNotEmpty() && currentIndex < itemList.size) {
                itemList[currentIndex]  = url
                itemNames[currentIndex] = name
            }
            applyInfoBarForCurrentItem()
            retryCount   = 0
            stuckSeconds = 0
            lastPosition = -1
            val mediaItem = MediaItem.fromUri(url)
            currentMediaItem = mediaItem
            loadingIndicator.visibility = View.VISIBLE
            errorText.visibility        = View.GONE
            player?.stop()
            player?.setMediaItem(mediaItem)
            player?.prepare()
            player?.play()
        }
    }

} // end class PlayerActivity
