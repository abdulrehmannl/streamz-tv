package com.streamztv.app.native_pages

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import okhttp3.Request
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import android.util.Log

/**
 * ApiService — handles VodDetailActivity / SeriesDetailActivity info fetches.
 * Simple OkHttp-based GET with safe JSON parsing. No Gson dependency needed.
 */
object ApiService {

    private const val TAG = "ApiService"

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(60, TimeUnit.SECONDS)
        .build()

    private fun getBaseUrl(ctx: Context): String {
        val server = NativePrefHelper.getServerUrl(ctx)
        val user   = NativePrefHelper.getUsername(ctx)
        val pass   = NativePrefHelper.getPassword(ctx)
        return "$server/player_api.php?username=$user&password=$pass"
    }

    fun buildVodUrl(ctx: Context, vodId: String, ext: String): String {
        val s = NativePrefHelper.getServerUrl(ctx)
        val u = NativePrefHelper.getUsername(ctx)
        val p = NativePrefHelper.getPassword(ctx)
        return "$s/movie/$u/$p/$vodId.$ext"
    }

    fun buildEpisodeUrl(ctx: Context, epId: String, ext: String): String {
        val s = NativePrefHelper.getServerUrl(ctx); val u = NativePrefHelper.getUsername(ctx); val p = NativePrefHelper.getPassword(ctx)
        return "$s/series/$u/$p/$epId.$ext"
    }

    private suspend fun get(url: String): String = withContext(Dispatchers.IO) {
        // NOTE: do NOT log 'url' — it contains username & password as query parameters
        val request = Request.Builder().url(url).build()
        client.newCall(request).execute().use { resp ->
            if (!resp.isSuccessful) throw Exception("HTTP ${resp.code}")
            resp.body?.string() ?: ""
        }
    }

    // ── VOD Info ─────────────────────────────────────────────────────────────
    suspend fun fetchVodInfo(ctx: Context, vodId: String): VodInfoResponse? {
        return try {
            val json = get("${getBaseUrl(ctx)}&action=get_vod_info&vod_id=$vodId")
            val root = JSONObject(json)
            val info = root.optJSONObject("info")
            if (info != null) {
                VodInfoResponse(
                    info = VodInfo(
                        director = info.optString("director"),
                        releaseDate = info.optString("releasedate"),
                        duration = info.optString("duration"),
                        durationSecs = info.optInt("duration_secs", 0),
                        genre = info.optString("genre"),
                        cast = info.optString("cast"),
                        rating = info.optString("rating").toDoubleOrNull() ?: 0.0,
                        plot = info.optString("plot"),
                        coverUrl = info.optString("cover_big").ifEmpty { info.optString("movie_image") }
                    )
                )
            } else null
        } catch (e: Exception) {
            Log.e(TAG, "fetchVodInfo failed: $e")
            null
        }
    }

    // ── Series Info ───────────────────────────────────────────────────────────
    suspend fun fetchSeriesInfo(ctx: Context, seriesId: String): SeriesInfoResponse? {
        return try {
            val json = get("${getBaseUrl(ctx)}&action=get_series_info&series_id=$seriesId")
            val root = JSONObject(json)
            val rawInfo = root.optJSONObject("info")
            val seriesInfo = rawInfo?.let {
                SeriesInfo(
                    director = it.optString("director"),
                    releaseDate = it.optString("releaseDate"),
                    genre = it.optString("genre"),
                    cast = it.optString("cast"),
                    rating = it.optString("rating").toDoubleOrNull() ?: 0.0,
                    plot = it.optString("plot"),
                    coverUrl = it.optString("cover")
                )
            }

            val epsRoot = root.optJSONObject("episodes")
            val episodes = mutableMapOf<String, List<EpisodeItem>>()
            if (epsRoot != null) {
                val keys = epsRoot.keys()
                while (keys.hasNext()) {
                    val season = keys.next()
                    val arr = epsRoot.optJSONArray(season) ?: continue
                    val epList = mutableListOf<EpisodeItem>()
                    for (i in 0 until arr.length()) {
                        val ep = arr.optJSONObject(i) ?: continue
                        epList.add(
                            EpisodeItem(
                                id = ep.optString("id"),
                                season = ep.optInt("season", season.toIntOrNull() ?: 1),
                                episodeNum = ep.optInt("episode_num", i + 1),
                                title = ep.optString("title"),
                                coverUrl = ep.optJSONObject("info")?.optString("movie_image") ?: "",
                                extension = ep.optString("container_extension", "mkv")
                            )
                        )
                    }
                    episodes[season] = epList
                }
            }
            SeriesInfoResponse(info = seriesInfo, episodes = episodes)
        } catch (e: Exception) {
            Log.e(TAG, "fetchSeriesInfo failed: $e")
            null
        }
    }
}
