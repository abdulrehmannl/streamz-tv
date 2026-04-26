package com.streamztv.app.native_pages

/** Series stream item from Xtream Codes API - mirrors Flutter SeriesModel */
data class SeriesItem(
    val seriesId: String = "",
    val name: String = "",
    val coverUrl: String = "",
    val categoryId: String = "",
    val categoryName: String = "",
    val rating: Double = 0.0,
    val plot: String = "",
    val cast: String = "",
    val director: String = "",
    val genre: String = "",
    val releaseDate: String = "",
    var serverUrl: String = "",
    var username: String = ""
)

/** SeriesInfo — metadata block from /get_series_info */
data class SeriesInfo(
    val director: String = "",
    val releaseDate: String = "",
    val genre: String = "",
    val cast: String = "",
    val rating: Double = 0.0,
    val plot: String = "",
    val coverUrl: String = "",
)

/** SeriesInfoResponse — top-level wrapper for /get_series_info */
data class SeriesInfoResponse(
    val info: SeriesInfo?,
    val episodes: Map<String, List<EpisodeItem>>?,
)

/** Individual episode */
data class EpisodeItem(
    val id: String = "",
    val season: Int = 1,
    val episodeNum: Int = 1,
    val title: String = "",
    val coverUrl: String = "",
    val extension: String = "mkv",
    var serverUrl: String = "",
    var username: String = ""
) {
    companion object {
        fun fromJson(ep: EpisodeItem, season: Int) = ep.copy(season = season)
    }
}

/** EpisodeInfo — extra episode metadata */
data class EpisodeInfo(
    val plot: String = "",
    val rating: Double = 0.0,
    val duration: String = ""
)
