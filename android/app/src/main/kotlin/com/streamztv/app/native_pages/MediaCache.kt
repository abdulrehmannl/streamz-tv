package com.streamztv.app.native_pages

/**
 * RAM cache — holds VOD/Series data after first load so switching tabs
 * is instant, matching Flutter's approach in vod_vm / series_vm.
 * Cleared on logout (call MediaCache.clear()).
 */
object MediaCache {
    var vodMovies: List<VodItem>? = null
    var vodCategories: List<CategoryItem>? = null
    var seriesList: List<SeriesItem>? = null
    var seriesCategories: List<CategoryItem>? = null

    fun clear() {
        vodMovies = null
        vodCategories = null
        seriesList = null
        seriesCategories = null
    }
}
