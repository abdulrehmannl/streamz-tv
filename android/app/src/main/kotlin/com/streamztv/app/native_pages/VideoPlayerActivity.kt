package com.streamztv.app.native_pages

import android.net.Uri
import android.os.Bundle
import android.view.KeyEvent
import android.widget.MediaController
import android.widget.VideoView
import androidx.appcompat.app.AppCompatActivity
import com.streamztv.app.R

/**
 * Simple VideoPlayerActivity using VideoView.
 * Replace with ExoPlayer for production quality.
 */
class VideoPlayerActivity : AppCompatActivity() {

    companion object {
        const val EXTRA_STREAM_URL = "stream_url"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TYPE = "type"
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_video_player)

        val url = intent.getStringExtra(EXTRA_STREAM_URL) ?: return
        val videoView = findViewById<VideoView>(R.id.video_view)
        val mc = MediaController(this)
        mc.setAnchorView(videoView)
        videoView.setMediaController(mc)
        videoView.setVideoURI(Uri.parse(url))
        videoView.requestFocus()
        videoView.start()
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_DOWN) {
            finish(); return true
        }
        return super.dispatchKeyEvent(event)
    }
}
