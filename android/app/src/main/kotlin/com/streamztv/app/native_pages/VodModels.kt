package com.streamztv.app.native_pages

/** VOD stream item from Xtream Codes API - mirrors Flutter VodModel */
data class VodItem(
    val streamId: String = "",
    val name: String = "",
    val coverUrl: String = "",
    val categoryId: String = "",
    val categoryName: String = "",
    val rating: Double = 0.0,
    val extension: String = "mp4",
    // Injected after fetch
    var serverUrl: String = "",
    var username: String = ""
)

/** VodInfo — Extended metadata returned by /get_vod_info */
data class VodInfo(
    val director: String = "",
    val releaseDate: String = "",
    val duration: String = "",
    val durationSecs: Int = 0,
    val genre: String = "",
    val cast: String = "",
    val rating: Double = 0.0,
    val plot: String = "",
    val coverUrl: String = "",
)

/** Top-level wrapper for /get_vod_info JSON response */
data class VodInfoResponse(val info: VodInfo?)
