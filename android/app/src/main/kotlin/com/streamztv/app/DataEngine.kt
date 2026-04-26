package com.streamztv.app

import com.streamztv.app.native_pages.NativePrefHelper
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.util.Log
import org.json.JSONArray
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.launch

import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.InputStream
import java.util.zip.GZIPInputStream

class DataEngineDbHelper(context: Context) : SQLiteOpenHelper(context, "streamz_data.db", null, 5) {
    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("""
            CREATE TABLE channels (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT,
                logoUrl TEXT,
                category TEXT,
                epgChannelId TEXT,
                isAdult INTEGER,
                streamId TEXT,
                serverUrl TEXT,
                username TEXT
            )
        """)
        db.execSQL("""
            CREATE TABLE categories (
                id TEXT PRIMARY KEY,
                name TEXT,
                displayOrder INTEGER DEFAULT 999
            )
        """)
        db.execSQL("""
            CREATE TABLE epg_programmes (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                channelId TEXT,
                title TEXT,
                desc TEXT,
                startTime INTEGER,
                endTime INTEGER
            )
        """)
        db.execSQL("""
            CREATE TABLE epg_display_names (
                displayName TEXT PRIMARY KEY,
                channelId TEXT
            )
        """)
        db.execSQL("""
            CREATE TABLE vod_movies (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                streamId TEXT,
                name TEXT,
                coverUrl TEXT,
                category TEXT,
                rating REAL,
                containerExtension TEXT,
                plot TEXT,
                cast TEXT,
                director TEXT,
                genre TEXT,
                releaseDate TEXT,
                duration INTEGER,
                serverUrl TEXT,
                username TEXT
            )
        """)
        db.execSQL("""
            CREATE TABLE series_list (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                seriesId TEXT,
                name TEXT,
                coverUrl TEXT,
                category TEXT,
                rating REAL,
                plot TEXT,
                cast TEXT,
                director TEXT,
                genre TEXT,
                releaseDate TEXT,
                lastModified TEXT,
                serverUrl TEXT,
                username TEXT
            )
        """)

        db.execSQL("""
            CREATE TABLE vod_favorites (
                streamId TEXT PRIMARY KEY
            )
        """)
        db.execSQL("""
            CREATE TABLE series_favorites (
                seriesId TEXT PRIMARY KEY
            )
        """)

        db.execSQL("CREATE INDEX idx_channels_streamId ON channels(streamId)")
        db.execSQL("CREATE INDEX idx_vod_category ON vod_movies(category)")
        db.execSQL("CREATE INDEX idx_vod_streamId ON vod_movies(streamId)")
        db.execSQL("CREATE INDEX idx_series_category ON series_list(category)")
        db.execSQL("CREATE INDEX idx_series_seriesId ON series_list(seriesId)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 5) {
            // Add displayOrder column if it doesn't exist
            try {
                db.execSQL("ALTER TABLE categories ADD COLUMN displayOrder INTEGER DEFAULT 999")
            } catch (e: Exception) {
                // Column might already exist
            }
        }
        // Don't drop tables - preserve existing data
    }
}

class DataEngine(private val context: Context) {
    private val dbHelper = DataEngineDbHelper(context)
    
    private val favoriteIds = HashSet<String>()
    private val categoryCountsCache = ConcurrentHashMap<String, Int>()
    private val currentProgrammeCache = ConcurrentHashMap<String, Map<String, Any>>()
    @Volatile
    private var lastEpgSyncTime: Long = 0L
    
    // ── VOD 24h cache timestamps ──────────────────────────────
    private var vodSyncTime: Long = 0L
    private val VOD_CACHE_MS = 24 * 3600 * 1000L

    // ── Series 24h cache timestamps ───────────────────────────
    private var seriesSyncTime: Long = 0L
    private val SERIES_CACHE_MS = 24 * 3600 * 1000L

    fun setFavorites(ids: List<String>) {
        favoriteIds.clear()
        favoriteIds.addAll(ids)
    }

    fun toggleFavorite(id: String): Boolean {
        return if (favoriteIds.contains(id)) {
            favoriteIds.remove(id)
            false
        } else {
            favoriteIds.add(id)
            true
        }
    }
    
    fun getFavorites(): List<String> = favoriteIds.toList()

    // ── VOD & Series Favorites natively handled ──────────────────────
    fun toggleVodFavorite(id: String): Boolean {
        val db = dbHelper.writableDatabase
        var isFav = false
        val c = db.rawQuery("SELECT 1 FROM vod_favorites WHERE streamId=?", arrayOf(id))
        if (c.moveToFirst()) isFav = true
        c.close()
        
        return if (isFav) {
            db.execSQL("DELETE FROM vod_favorites WHERE streamId=?", arrayOf(id))
            false
        } else {
            db.execSQL("INSERT INTO vod_favorites (streamId) VALUES (?)", arrayOf(id))
            true
        }
    }

    fun getVodFavorites(): List<String> {
        val list = mutableListOf<String>()
        val db = dbHelper.readableDatabase
        val c = db.rawQuery("SELECT streamId FROM vod_favorites", null)
        try { while (c.moveToNext()) list.add(c.getString(0)) } finally { c.close() }
        return list
    }

    fun toggleSeriesFavorite(id: String): Boolean {
        val db = dbHelper.writableDatabase
        var isFav = false
        val c = db.rawQuery("SELECT 1 FROM series_favorites WHERE seriesId=?", arrayOf(id))
        if (c.moveToFirst()) isFav = true
        c.close()

        return if (isFav) {
            db.execSQL("DELETE FROM series_favorites WHERE seriesId=?", arrayOf(id))
            false
        } else {
            db.execSQL("INSERT INTO series_favorites (seriesId) VALUES (?)", arrayOf(id))
            true
        }
    }

    fun getSeriesFavorites(): List<String> {
        val list = mutableListOf<String>()
        val db = dbHelper.readableDatabase
        val c = db.rawQuery("SELECT seriesId FROM series_favorites", null)
        try { while (c.moveToNext()) list.add(c.getString(0)) } finally { c.close() }
        return list
    }


    
    fun clearCaches() {
        categoryCountsCache.clear()
        currentProgrammeCache.clear()
    }

    /// ITEM 4: Clear all data on logout — SQLite tables, in-memory caches, timestamps
    fun clearAllData() {
        val db = dbHelper.writableDatabase
        db.beginTransaction()
        try {
            // Clear all SQLite tables
            db.execSQL("DELETE FROM channels")
            db.execSQL("DELETE FROM categories")
            db.execSQL("DELETE FROM epg_programmes")
            db.execSQL("DELETE FROM epg_display_names")
            db.execSQL("DELETE FROM vod_movies")
            db.execSQL("DELETE FROM series_list")
            db.execSQL("DELETE FROM vod_favorites")
            db.execSQL("DELETE FROM series_favorites")

            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }

        // Clear in-memory caches
        clearCaches()
        favoriteIds.clear()
        lastEpgSyncTime = 0L
        vodSyncTime = 0L
        seriesSyncTime = 0L

        android.util.Log.i("DataEngine", "All data cleared on logout")
    }

    private fun fetchPost(urlString: String, postData: String): String {
        var attempts = 0
        val maxAttempts = 3
        while (attempts < maxAttempts) {
            try {
                val url = URL(urlString)
                val conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 15000
                conn.readTimeout = 30000
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                
                java.io.OutputStreamWriter(conn.outputStream).use { writer ->
                    writer.write(postData)
                    writer.flush()
                }

                return conn.inputStream.use { stream ->
                    InputStreamReader(stream, "UTF-8").use { reader ->
                        BufferedReader(reader).use { buffer ->
                            val response = StringBuilder()
                            var line: String?
                            while (buffer.readLine().also { line = it } != null) {
                                response.append(line)
                            }
                            response.toString()
                        }
                    }
                }
            } catch (e: Exception) {
                attempts++
                if (attempts >= maxAttempts) throw Exception("Network or synchronization error occurred.")
                Thread.sleep((1000 * Math.pow(2.0, attempts - 1.0)).toLong())
            }
        }
        return ""
    }

    // ═══════════════════════════════════════════════════════
    // CHANNELS
    // ═══════════════════════════════════════════════════════

    fun syncChannels(serverUrl: String, username: String, password: String, result: (Boolean, String?) -> Unit) {
        NativePrefHelper.saveLogin(context, serverUrl, username, password)
        kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
            try {
                val rootCatUrl = "$serverUrl/player_api.php"
                val postParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_live_categories"
                val catJson = fetchPost(rootCatUrl, postParams)
                val catArray = JSONArray(catJson)
                
                val catMap = HashMap<String, String>()
                val db = dbHelper.writableDatabase
                db.beginTransaction()
                try {
                    db.execSQL("DELETE FROM categories")
                    val insertCat = db.compileStatement("INSERT INTO categories (id, name, displayOrder) VALUES (?, ?, ?)")
                    try {
                    for (i in 0 until catArray.length()) {
                        val obj = catArray.getJSONObject(i)
                        val id = obj.optString("category_id")
                        val name = obj.optString("category_name")
                        if (id.isNotEmpty() && name.isNotEmpty()) {
                            catMap[id] = name
                            insertCat.bindString(1, id)
                            insertCat.bindString(2, name)
                            insertCat.bindLong(3, i.toLong()) // displayOrder = array position
                            insertCat.executeInsert()
                        }
                    }
                    } finally {
                        insertCat.close()
                    }
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }

                val streamsUrl = "$serverUrl/player_api.php"
                val streamParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_live_streams"
                val streamsJson = fetchPost(streamsUrl, streamParams)
                val streamsArray = JSONArray(streamsJson)

                db.beginTransaction()
                try {
                    db.execSQL("DELETE FROM channels")
                    val insertCh = db.compileStatement("""
                        INSERT INTO channels (name, logoUrl, category, epgChannelId, isAdult, streamId, serverUrl, username)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                    """)
                    try {

                    for (i in 0 until streamsArray.length()) {
                        val obj = streamsArray.getJSONObject(i)
                        val name = obj.optString("name").trim()
                        val catId = obj.optString("category_id")
                        val category = catMap[catId]?.trim()?.ifEmpty { "General" } ?: "General"
                        val epgId = obj.optString("epg_channel_id").trim().let { if (it == "null") "" else it }
                        val isAdultFlag = obj.optInt("is_adult", 0)
                        
                        val isAdult = if (isAdultFlag == 1 || name.uppercase().contains("XXX") || category.uppercase().contains("ADULT")) 1 else 0
                        val streamId = obj.optString("stream_id")
                        val logo = obj.optString("stream_icon")

                        insertCh.bindString(1, name)
                        insertCh.bindString(2, logo)
                        insertCh.bindString(3, category)
                        insertCh.bindString(4, epgId)
                        insertCh.bindLong(5, isAdult.toLong())
                        insertCh.bindString(6, streamId)
                        insertCh.bindString(7, serverUrl)
                        insertCh.bindString(8, username)
                        insertCh.executeInsert()
                    } // closes for loop
                    } finally {
                        insertCh.close()
                    }
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }
                
                clearCaches()
                result(true, null)
            } catch (e: Exception) {
                android.util.Log.e("DataEngine", "Channel sync error: ${e.message}")
                result(false, "Channel Sync failed: Network or parsing issue.")
            }
        }
    }

    fun getCategories(): List<String> {
        val list = mutableListOf<String>()
        val db = dbHelper.readableDatabase
        // Query categories table ordered by displayOrder for consistent, lag-free ordering
        val cursor = db.rawQuery("SELECT name FROM categories ORDER BY displayOrder", null)
        try {
            while (cursor.moveToNext()) {
                list.add(cursor.getString(0))
            }
        } finally {
            cursor.close()
        }
        // If categories table is empty, fall back to distinct categories from channels
        if (list.isEmpty()) {
            val fallbackCursor = db.rawQuery("SELECT DISTINCT category FROM channels ORDER BY category", null)
            try {
                while (fallbackCursor.moveToNext()) {
                    list.add(fallbackCursor.getString(0))
                }
            } finally {
                fallbackCursor.close()
            }
        }
        return list
    }

    fun getChannels(category: String, limit: Int, offset: Int, favoriteIds: List<String>): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = if (category == "All Channels" || category.isEmpty()) {
            db.rawQuery("SELECT name, logoUrl, category, epgChannelId, isAdult, streamId, serverUrl, username FROM channels LIMIT ? OFFSET ?", arrayOf(limit.toString(), offset.toString()))
        } else if (category == "Favorites") {
            if (favoriteIds.isEmpty()) return emptyList()
            val placeholders = favoriteIds.joinToString(",") { "?" }
            val args = favoriteIds.toTypedArray() + arrayOf(limit.toString(), offset.toString())
            db.rawQuery("SELECT name, logoUrl, category, epgChannelId, isAdult, streamId, serverUrl, username FROM channels WHERE streamId IN ($placeholders) LIMIT ? OFFSET ?", args)
        } else {
            db.rawQuery("SELECT name, logoUrl, category, epgChannelId, isAdult, streamId, serverUrl, username FROM channels WHERE category = ? LIMIT ? OFFSET ?", arrayOf(category, limit.toString(), offset.toString()))
        }
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["name"] = cursor.getString(0) ?: ""
                map["logoUrl"] = cursor.getString(1) ?: ""
                map["category"] = cursor.getString(2) ?: ""
                map["epgChannelId"] = cursor.getString(3) ?: ""
                map["isAdult"] = cursor.getInt(4) == 1
                map["streamId"] = cursor.getString(5) ?: ""
                map["serverUrl"] = cursor.getString(6) ?: ""
                map["username"] = cursor.getString(7) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    fun searchChannels(query: String, limit: Int, offset: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery(
            "SELECT name, logoUrl, category, epgChannelId, isAdult, streamId, serverUrl, username FROM channels WHERE name LIKE ? LIMIT ? OFFSET ?",
            arrayOf("%$query%", limit.toString(), offset.toString())
        )
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["name"] = cursor.getString(0) ?: ""
                map["logoUrl"] = cursor.getString(1) ?: ""
                map["category"] = cursor.getString(2) ?: ""
                map["epgChannelId"] = cursor.getString(3) ?: ""
                map["isAdult"] = cursor.getInt(4) == 1
                map["streamId"] = cursor.getString(5) ?: ""
                map["serverUrl"] = cursor.getString(6) ?: ""
                map["username"] = cursor.getString(7) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    fun getCategoryCounts(): Map<String, Int> {
        if (categoryCountsCache.isNotEmpty()) {
            return categoryCountsCache
        }
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery("SELECT category, COUNT(*) FROM channels GROUP BY category", null)
        try {
            while (cursor.moveToNext()) {
                val cat = cursor.getString(0)
                val count = cursor.getInt(1)
                categoryCountsCache[cat] = count
            }
        } finally {
            cursor.close()
        }
        return categoryCountsCache
    }

    fun getChannelCount(category: String, favoriteIds: List<String>): Int {
        var count = 0
        val db = dbHelper.readableDatabase
        val cursor = if (category == "All Channels" || category.isEmpty()) {
            db.rawQuery("SELECT COUNT(*) FROM channels", null)
        } else if (category == "Favorites") {
            if (favoriteIds.isEmpty()) return 0
            val placeholders = favoriteIds.joinToString(",") { "?" }
            db.rawQuery("SELECT COUNT(*) FROM channels WHERE streamId IN ($placeholders)", favoriteIds.toTypedArray())
        } else {
            db.rawQuery("SELECT COUNT(*) FROM channels WHERE category = ?", arrayOf(category))
        }
        try {
            if (cursor.moveToFirst()) {
                count = cursor.getInt(0)
            }
        } finally {
            cursor.close()
        }
        return count
    }

    // ═══════════════════════════════════════════════════════
    // VOD
    // ═══════════════════════════════════════════════════════

    fun syncVod(serverUrl: String, username: String, password: String, result: (Boolean, String?) -> Unit) {
        NativePrefHelper.saveLogin(context, serverUrl, username, password)
        kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
            try {
                val catUrl = "$serverUrl/player_api.php"
                val catParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_vod_categories"
                val catJson = fetchPost(catUrl, catParams)
                val catArray = JSONArray(catJson)
                val catMap = HashMap<String, String>()
                for (i in 0 until catArray.length()) {
                    val obj = catArray.getJSONObject(i)
                    val id = obj.optString("category_id")
                    val name = obj.optString("category_name")
                    if (id.isNotEmpty() && name.isNotEmpty()) catMap[id] = name
                }

                // Fetch streams efficiently using POST
                val streamsUrl = "$serverUrl/player_api.php"
                val streamParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_vod_streams"
                
                val url = URL(streamsUrl)
                val conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 15000
                conn.readTimeout = 120000
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Accept-Encoding", "gzip")
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                
                java.io.OutputStreamWriter(conn.outputStream).use { writer ->
                    writer.write(streamParams)
                    writer.flush()
                }

                val db = dbHelper.writableDatabase
                db.beginTransaction()
                try {
                    db.execSQL("DELETE FROM vod_movies")
                    val insert = db.compileStatement("""
                        INSERT INTO vod_movies
                        (streamId, name, coverUrl, category, rating, containerExtension, plot, cast, director, genre, releaseDate, duration, serverUrl, username)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """)
                    try {

                    var stream: InputStream = conn.inputStream
                    if ("gzip".equals(conn.contentEncoding, ignoreCase = true)) {
                        stream = GZIPInputStream(stream)
                    }
                    val reader = android.util.JsonReader(BufferedReader(InputStreamReader(stream, "UTF-8"), 65536))
                    var token = reader.peek()
                    if (token == android.util.JsonToken.BEGIN_ARRAY) {
                        reader.beginArray()
                        while (reader.hasNext()) {
                            var streamId = ""
                            var name = ""
                            var coverUrl = ""
                            var catId = ""
                            var rating = 0.0
                            var containerExt = "mp4"
                            var plot = ""
                            var cast = ""
                            var director = ""
                            var genre = ""
                            var releaseDate = ""
                            var duration = 0L

                            if (reader.peek() == android.util.JsonToken.BEGIN_OBJECT) {
                                reader.beginObject()
                                while (reader.hasNext()) {
                                    val key = reader.nextName()
                                    if (reader.peek() == android.util.JsonToken.NULL) {
                                        reader.nextNull()
                                        continue
                                    }
                                    when (key) {
                                        "stream_id" -> streamId = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                        "name" -> name = reader.nextString().trim()
                                        "stream_icon" -> coverUrl = reader.nextString()
                                        "category_id" -> catId = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                        "rating" -> {
                                            val rStr = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextDouble().toString() else reader.nextString()
                                            rating = rStr.toDoubleOrNull() ?: 0.0
                                        }
                                        "container_extension" -> containerExt = reader.nextString()
                                        "plot" -> plot = reader.nextString()
                                        "cast" -> cast = reader.nextString()
                                        "director" -> director = reader.nextString()
                                        "genre" -> genre = reader.nextString()
                                        "release_date" -> releaseDate = reader.nextString()
                                        "duration_secs" -> {
                                            val dStr = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                            duration = dStr.toLongOrNull() ?: 0L
                                        }
                                        else -> reader.skipValue()
                                    }
                                }
                                reader.endObject()

                                val cat = catMap[catId]?.ifEmpty { "General" } ?: "General"
                                insert.bindString(1, streamId)
                                insert.bindString(2, name)
                                insert.bindString(3, coverUrl)
                                insert.bindString(4, cat)
                                insert.bindDouble(5, rating)
                                insert.bindString(6, containerExt)
                                insert.bindString(7, plot)
                                insert.bindString(8, cast)
                                insert.bindString(9, director)
                                insert.bindString(10, genre)
                                insert.bindString(11, releaseDate)
                                insert.bindLong(12, duration)
                                insert.bindString(13, serverUrl)
                                insert.bindString(14, username)
                                insert.executeInsert()
                            } else {
                                reader.skipValue()
                            }
                        }
                        reader.endArray()
                    } else {
                        // Sometimes empty object {} is returned. Just skip it.
                        reader.skipValue()
                    }
                    reader.close()
                    } finally {
                        insert.close()
                    }
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }

                vodSyncTime = System.currentTimeMillis()
                result(true, null)
            } catch (e: Exception) {
                android.util.Log.e("DataEngine", "VOD sync error: ${e.message}")
                result(false, "VOD Sync failed: Network or parsing issue.")
            } catch (e: Error) {
                android.util.Log.e("DataEngine", "Native Error during VOD sync: ${e.message}")
                result(false, "Native memory error occurred during VOD sync.")
            }
        }
    }

    fun isVodCacheValid(): Boolean {
        if (vodSyncTime == 0L) {
            // Check if table has data
            val db = dbHelper.readableDatabase
            val cur = db.rawQuery("SELECT COUNT(*) FROM vod_movies", null)
            var count = 0
            try { if (cur.moveToFirst()) count = cur.getInt(0) } finally { cur.close() }
            return count > 0
        }
        return (System.currentTimeMillis() - vodSyncTime) < VOD_CACHE_MS
    }

    fun getVodCategories(): List<String> {
        val list = mutableListOf<String>()
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery("SELECT DISTINCT category FROM vod_movies", null)
        try {
            while (cursor.moveToNext()) list.add(cursor.getString(0))
        } finally {
            cursor.close()
        }
        return processCategories(list, isLive = false)
    }

    fun getVodPage(category: String, limit: Int, offset: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = when {
            category == "ALL" || category.isEmpty() ->
                db.rawQuery("SELECT streamId, name, coverUrl, category, rating, containerExtension, plot, [cast], director, genre, releaseDate, duration, serverUrl, username FROM vod_movies LIMIT ? OFFSET ?",
                    arrayOf(limit.toString(), offset.toString()))
            category == "FAVOURITES" -> {
                db.rawQuery("SELECT streamId, name, coverUrl, category, rating, containerExtension, plot, [cast], director, genre, releaseDate, duration, serverUrl, username FROM vod_movies WHERE streamId IN (SELECT streamId FROM vod_favorites) LIMIT ? OFFSET ?", arrayOf(limit.toString(), offset.toString()))
            }
            else ->
                db.rawQuery("SELECT streamId, name, coverUrl, category, rating, containerExtension, plot, [cast], director, genre, releaseDate, duration, serverUrl, username FROM vod_movies WHERE category = ? LIMIT ? OFFSET ?",
                    arrayOf(category, limit.toString(), offset.toString()))
        }
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["streamId"]           = cursor.getString(0) ?: ""
                map["name"]               = cursor.getString(1) ?: ""
                map["coverUrl"]           = cursor.getString(2) ?: ""
                map["category"]           = cursor.getString(3) ?: ""
                map["rating"]             = cursor.getDouble(4)
                map["containerExtension"] = cursor.getString(5) ?: "mp4"
                map["plot"]               = cursor.getString(6) ?: ""
                map["cast"]               = cursor.getString(7) ?: ""
                map["director"]           = cursor.getString(8) ?: ""
                map["genre"]              = cursor.getString(9) ?: ""
                map["releaseDate"]        = cursor.getString(10) ?: ""
                map["duration"]           = cursor.getInt(11)
                map["serverUrl"]          = cursor.getString(12) ?: ""
                map["username"]           = cursor.getString(13) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    fun getVodCount(category: String): Int {
        val db = dbHelper.readableDatabase
        val cursor = when {
            category == "ALL" || category.isEmpty() ->
                db.rawQuery("SELECT COUNT(*) FROM vod_movies", null)
            category == "FAVOURITES" -> {
                db.rawQuery("SELECT COUNT(*) FROM vod_movies WHERE streamId IN (SELECT streamId FROM vod_favorites)", null)
            }
            else ->
                db.rawQuery("SELECT COUNT(*) FROM vod_movies WHERE category = ?", arrayOf(category))
        }
        var count = 0
        try { if (cursor.moveToFirst()) count = cursor.getInt(0) } finally { cursor.close() }
        return count
    }

    fun searchVod(query: String, limit: Int, offset: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery(
            "SELECT streamId, name, coverUrl, category, rating, containerExtension, plot, [cast], director, genre, releaseDate, duration, serverUrl, username FROM vod_movies WHERE name LIKE ? LIMIT ? OFFSET ?",
            arrayOf("%$query%", limit.toString(), offset.toString())
        )
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["streamId"]           = cursor.getString(0) ?: ""
                map["name"]               = cursor.getString(1) ?: ""
                map["coverUrl"]           = cursor.getString(2) ?: ""
                map["category"]           = cursor.getString(3) ?: ""
                map["rating"]             = cursor.getDouble(4)
                map["containerExtension"] = cursor.getString(5) ?: "mp4"
                map["plot"]               = cursor.getString(6) ?: ""
                map["cast"]               = cursor.getString(7) ?: ""
                map["director"]           = cursor.getString(8) ?: ""
                map["genre"]              = cursor.getString(9) ?: ""
                map["releaseDate"]        = cursor.getString(10) ?: ""
                map["duration"]           = cursor.getInt(11)
                map["serverUrl"]          = cursor.getString(12) ?: ""
                map["username"]           = cursor.getString(13) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    // ═══════════════════════════════════════════════════════
    // SERIES
    // ═══════════════════════════════════════════════════════

    fun syncSeries(serverUrl: String, username: String, password: String, result: (Boolean, String?) -> Unit) {
        NativePrefHelper.saveLogin(context, serverUrl, username, password)
        kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
            try {
                val catUrl = "$serverUrl/player_api.php"
                val catParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_series_categories"
                val catJson = fetchPost(catUrl, catParams)
                val catArray = JSONArray(catJson)
                val catMap = HashMap<String, String>()
                for (i in 0 until catArray.length()) {
                    val obj = catArray.getJSONObject(i)
                    val id = obj.optString("category_id")
                    val name = obj.optString("category_name")
                    if (id.isNotEmpty() && name.isNotEmpty()) catMap[id] = name
                }

                val streamsUrl = "$serverUrl/player_api.php"
                val streamParams = "username=${java.net.URLEncoder.encode(username, "UTF-8")}&password=${java.net.URLEncoder.encode(password, "UTF-8")}&action=get_series"
                val url = URL(streamsUrl)
                val conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 15000
                conn.readTimeout = 120000
                conn.requestMethod = "POST"
                conn.doOutput = true
                conn.setRequestProperty("Accept-Encoding", "gzip")
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                
                java.io.OutputStreamWriter(conn.outputStream).use { writer ->
                    writer.write(streamParams)
                    writer.flush()
                }

                val db = dbHelper.writableDatabase
                db.beginTransaction()
                try {
                    db.execSQL("DELETE FROM series_list")
                    val insert = db.compileStatement("""
                        INSERT INTO series_list
                        (seriesId, name, coverUrl, category, rating, plot, cast, director, genre, releaseDate, lastModified, serverUrl, username)
                        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """)
                    try {

                    var stream: InputStream = conn.inputStream
                    if ("gzip".equals(conn.contentEncoding, ignoreCase = true)) {
                        stream = GZIPInputStream(stream)
                    }
                    val reader = android.util.JsonReader(BufferedReader(InputStreamReader(stream, "UTF-8"), 65536))
                    var token = reader.peek()
                    if (token == android.util.JsonToken.BEGIN_ARRAY) {
                        reader.beginArray()
                        while (reader.hasNext()) {
                            var seriesId = ""
                            var name = ""
                            var coverUrl = ""
                            var catId = ""
                            var rating = 0.0
                            var plot = ""
                            var cast = ""
                            var director = ""
                            var genre = ""
                            var releaseDate = ""
                            var lastModified = ""

                            if (reader.peek() == android.util.JsonToken.BEGIN_OBJECT) {
                                reader.beginObject()
                                while (reader.hasNext()) {
                                    val key = reader.nextName()
                                    if (reader.peek() == android.util.JsonToken.NULL) {
                                        reader.nextNull()
                                        continue
                                    }
                                    when (key) {
                                        "series_id" -> {
                                            val sStr = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                            seriesId = sStr
                                        }
                                        "id" -> {
                                            val iStr = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                            if (seriesId.isEmpty()) seriesId = iStr
                                        }
                                        "name" -> name = reader.nextString().trim()
                                        "cover" -> coverUrl = reader.nextString()
                                        "category_id" -> catId = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextLong().toString() else reader.nextString()
                                        "rating" -> {
                                            val rStr = if (reader.peek() == android.util.JsonToken.NUMBER) reader.nextDouble().toString() else reader.nextString()
                                            rating = rStr.toDoubleOrNull() ?: 0.0
                                        }
                                        "plot" -> plot = reader.nextString()
                                        "cast" -> cast = reader.nextString()
                                        "director" -> director = reader.nextString()
                                        "genre" -> genre = reader.nextString()
                                        "release_date" -> releaseDate = reader.nextString()
                                        "last_modified" -> lastModified = reader.nextString()
                                        else -> reader.skipValue()
                                    }
                                }
                                reader.endObject()

                                val cat = catMap[catId]?.ifEmpty { "General" } ?: "General"
                                insert.bindString(1, seriesId)
                                insert.bindString(2, name)
                                insert.bindString(3, coverUrl)
                                insert.bindString(4, cat)
                                insert.bindDouble(5, rating)
                                insert.bindString(6, plot)
                                insert.bindString(7, cast)
                                insert.bindString(8, director)
                                insert.bindString(9, genre)
                                insert.bindString(10, releaseDate)
                                insert.bindString(11, lastModified)
                                insert.bindString(12, serverUrl)
                                insert.bindString(13, username)
                                insert.executeInsert()
                            } else {
                                reader.skipValue()
                            }
                        }
                        reader.endArray()
                    } else {
                        reader.skipValue()
                    }
                    reader.close()
                    } finally {
                        insert.close()
                    }
                    db.setTransactionSuccessful()
                } finally {
                    db.endTransaction()
                }

                seriesSyncTime = System.currentTimeMillis()
                result(true, null)
            } catch (e: Exception) {
                android.util.Log.e("DataEngine", "Series sync error: ${e.message}")
                result(false, "Series Sync failed: Network or parsing issue.")
            } catch (e: Error) {
                // Catch OutOfMemoryError and other critical native errors
                android.util.Log.e("DataEngine", "Native Error during Series sync: ${e.message}")
                result(false, "Native memory error occurred during Series sync.")
            }
        }
    }

    fun isSeriesCacheValid(): Boolean {
        if (seriesSyncTime == 0L) {
            val db = dbHelper.readableDatabase
            val cur = db.rawQuery("SELECT COUNT(*) FROM series_list", null)
            var count = 0
            try { if (cur.moveToFirst()) count = cur.getInt(0) } finally { cur.close() }
            return count > 0
        }
        return (System.currentTimeMillis() - seriesSyncTime) < SERIES_CACHE_MS
    }

    fun getSeriesCategories(): List<String> {
        val list = mutableListOf<String>()
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery("SELECT DISTINCT category FROM series_list", null)
        try {
            while (cursor.moveToNext()) list.add(cursor.getString(0))
        } finally {
            cursor.close()
        }
        return processCategories(list, isLive = false)
    }

    fun getSeriesPage(category: String, limit: Int, offset: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = when {
            category == "ALL" || category.isEmpty() ->
                db.rawQuery("SELECT seriesId, name, coverUrl, category, rating, plot, [cast], director, genre, releaseDate, lastModified, serverUrl, username FROM series_list LIMIT ? OFFSET ?",
                    arrayOf(limit.toString(), offset.toString()))
            category == "FAVOURITES" -> {
                db.rawQuery("SELECT seriesId, name, coverUrl, category, rating, plot, [cast], director, genre, releaseDate, lastModified, serverUrl, username FROM series_list WHERE seriesId IN (SELECT seriesId FROM series_favorites) LIMIT ? OFFSET ?", arrayOf(limit.toString(), offset.toString()))
            }
            else ->
                db.rawQuery("SELECT seriesId, name, coverUrl, category, rating, plot, [cast], director, genre, releaseDate, lastModified, serverUrl, username FROM series_list WHERE category = ? LIMIT ? OFFSET ?",
                    arrayOf(category, limit.toString(), offset.toString()))
        }
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["seriesId"]     = cursor.getString(0) ?: ""
                map["name"]         = cursor.getString(1) ?: ""
                map["coverUrl"]     = cursor.getString(2) ?: ""
                map["category"]     = cursor.getString(3) ?: ""
                map["rating"]       = cursor.getDouble(4)
                map["plot"]         = cursor.getString(5) ?: ""
                map["cast"]         = cursor.getString(6) ?: ""
                map["director"]     = cursor.getString(7) ?: ""
                map["genre"]        = cursor.getString(8) ?: ""
                map["releaseDate"]  = cursor.getString(9) ?: ""
                map["lastModified"] = cursor.getString(10) ?: ""
                map["serverUrl"]    = cursor.getString(11) ?: ""
                map["username"]     = cursor.getString(12) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    fun getSeriesCount(category: String): Int {
        val db = dbHelper.readableDatabase
        val cursor = when {
            category == "ALL" || category.isEmpty() ->
                db.rawQuery("SELECT COUNT(*) FROM series_list", null)
            category == "FAVOURITES" -> {
                db.rawQuery("SELECT COUNT(*) FROM series_list WHERE seriesId IN (SELECT seriesId FROM series_favorites)", null)
            }
            else ->
                db.rawQuery("SELECT COUNT(*) FROM series_list WHERE category = ?", arrayOf(category))
        }
        var count = 0
        try { if (cursor.moveToFirst()) count = cursor.getInt(0) } finally { cursor.close() }
        return count
    }

    fun searchSeries(query: String, limit: Int, offset: Int): List<Map<String, Any>> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        val cursor = db.rawQuery(
            "SELECT seriesId, name, coverUrl, category, rating, plot, [cast], director, genre, releaseDate, lastModified, serverUrl, username FROM series_list WHERE name LIKE ? LIMIT ? OFFSET ?",
            arrayOf("%$query%", limit.toString(), offset.toString())
        )
        try {
            while (cursor.moveToNext()) {
                val map = HashMap<String, Any>()
                map["seriesId"]     = cursor.getString(0) ?: ""
                map["name"]         = cursor.getString(1) ?: ""
                map["coverUrl"]     = cursor.getString(2) ?: ""
                map["category"]     = cursor.getString(3) ?: ""
                map["rating"]       = cursor.getDouble(4)
                map["plot"]         = cursor.getString(5) ?: ""
                map["cast"]         = cursor.getString(6) ?: ""
                map["director"]     = cursor.getString(7) ?: ""
                map["genre"]        = cursor.getString(8) ?: ""
                map["releaseDate"]  = cursor.getString(9) ?: ""
                map["lastModified"] = cursor.getString(10) ?: ""
                map["serverUrl"]    = cursor.getString(11) ?: ""
                map["username"]     = cursor.getString(12) ?: ""
                list.add(map)
            }
        } finally {
            cursor.close()
        }
        return list
    }

    // ═══════════════════════════════════════════════════════
    // EPG
    // ═══════════════════════════════════════════════════════

    fun getEpgForChannel(channelId: String, name: String?): Map<String, Any> {
        val list = mutableListOf<Map<String, Any>>()
        val db = dbHelper.readableDatabase
        var queryId = channelId

        if (queryId.isEmpty() && name != null) {
            val norm = normaliseName(name)
            android.util.Log.d("EPG", "Channel: $name, Normalised: $norm")
            
            var matchedId: String? = null
            
            var c = db.rawQuery("SELECT channelId FROM epg_display_names WHERE displayName = ?", arrayOf(norm))
            try {
                while (c.moveToNext()) {
                    val possibleId = c.getString(0) ?: ""
                    var count = 0
                    val pc = db.rawQuery("SELECT COUNT(*) FROM epg_programmes WHERE channelId = ?", arrayOf(possibleId))
                    if (pc.moveToFirst()) count = pc.getInt(0)
                    pc.close()
                    android.util.Log.d("EPG", "Exact Match Candidate: $possibleId, Programmes: $count")
                    if (count > 0) { matchedId = possibleId; break }
                }
            } finally { c.close() }
            
            if (matchedId == null) {
                c = db.rawQuery("SELECT channelId FROM epg_display_names WHERE displayName LIKE ?", arrayOf("%$norm%"))
                try {
                    while (c.moveToNext()) {
                        val possibleId = c.getString(0) ?: ""
                        var count = 0
                        val pc = db.rawQuery("SELECT COUNT(*) FROM epg_programmes WHERE channelId = ?", arrayOf(possibleId))
                        if (pc.moveToFirst()) count = pc.getInt(0)
                        pc.close()
                        android.util.Log.d("EPG", "Fuzzy Match Candidate: $possibleId, Programmes: $count")
                        if (count > 0) { matchedId = possibleId; break }
                    }
                } finally { c.close() }
            }
            
            if (matchedId != null) {
                queryId = matchedId
                android.util.Log.d("EPG", "Successfully matched to channelId: $queryId")
            } else {
                android.util.Log.d("EPG", "No match found for: $norm")
            }
        }

        if (queryId.isNotEmpty()) {
            val cursor = db.rawQuery("SELECT title, desc, startTime, endTime FROM epg_programmes WHERE channelId = ? ORDER BY startTime ASC", arrayOf(queryId))
            try {
                while (cursor.moveToNext()) {
                    val map = HashMap<String, Any>()
                    map["title"] = cursor.getString(0) ?: ""
                    map["description"] = cursor.getString(1) ?: ""
                    map["startTime"] = cursor.getLong(2)
                    map["endTime"] = cursor.getLong(3)
                    list.add(map)
                }
            } finally { cursor.close() }
        }
        
        val result = HashMap<String, Any>()
        result["matchedId"] = queryId
        result["programmes"] = list
        return result
    }

    fun getEpgForChannelsBatch(channelIds: List<String>): Map<String, List<Map<String, Any>>> {
        if (channelIds.isEmpty()) return emptyMap()
        val result = HashMap<String, MutableList<Map<String, Any>>>()
        
        val db = dbHelper.readableDatabase
        val placeholders = channelIds.joinToString(",") { "?" }
        val cursor = db.rawQuery(
            "SELECT channelId, title, desc, startTime, endTime FROM epg_programmes " +
            "WHERE channelId IN ($placeholders) ORDER BY startTime ASC",
            channelIds.toTypedArray()
        )
        try {
            while (cursor.moveToNext()) {
                val chId = cursor.getString(0)
                val map = HashMap<String, Any>()
                map["title"] = cursor.getString(1) ?: ""
                map["description"] = cursor.getString(2) ?: ""
                map["startTime"] = cursor.getLong(3)
                map["endTime"] = cursor.getLong(4)
                result.getOrPut(chId) { mutableListOf() }.add(map)
            }
        } finally { cursor.close() }
        return result
    }

    fun getEpgStats(): Map<String, Any> {
        val db = dbHelper.readableDatabase
        var totalProgrammes = 0
        var channelsWithEpg = 0
        var totalChannels = 0
        val sample = HashMap<String, Int>()
        
        var cursor = db.rawQuery("SELECT COUNT(*) FROM channels", null)
        try { if (cursor.moveToFirst()) totalChannels = cursor.getInt(0) } finally { cursor.close() }

        cursor = db.rawQuery("SELECT COUNT(*) FROM epg_programmes", null)
        try { if (cursor.moveToFirst()) totalProgrammes = cursor.getInt(0) } finally { cursor.close() }
        
        cursor = db.rawQuery("SELECT COUNT(DISTINCT channelId) FROM epg_programmes", null)
        try { if (cursor.moveToFirst()) channelsWithEpg = cursor.getInt(0) } finally { cursor.close() }
        
        cursor = db.rawQuery("SELECT channelId, COUNT(*) FROM epg_programmes GROUP BY channelId LIMIT 5", null)
        try {
            while (cursor.moveToNext()) {
                val id = cursor.getString(0) ?: ""
                val count = cursor.getInt(1)
                sample[id] = count
            }
        } finally { cursor.close() }
        
        val map = HashMap<String, Any>()
        map["totalChannels"] = totalChannels
        map["totalProgrammes"] = totalProgrammes
        map["channelsWithEpg"] = channelsWithEpg
        map["lastSyncTime"] = lastEpgSyncTime
        map["sample"] = sample
        return map
    }

    fun getDisplayNameMap(): Map<String, String> {
        val db = dbHelper.readableDatabase
        val map = HashMap<String, String>()
        val cursor = db.rawQuery("""
            SELECT d.displayName, d.channelId 
            FROM epg_display_names d 
            INNER JOIN (
                SELECT channelId, COUNT(*) as cnt 
                FROM epg_programmes 
                GROUP BY channelId
            ) p ON d.channelId = p.channelId 
            ORDER BY p.cnt ASC
        """.trimIndent(), null)
        try {
            while (cursor.moveToNext()) {
                val dn = cursor.getString(0) ?: ""
                val cid = cursor.getString(1) ?: ""
                map[dn] = cid
            }
        } finally { cursor.close() }
        return map
    }

    fun syncEpg(epgUrl: String, clearOld: Boolean, result: (Boolean, String?) -> Unit) {
        kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.IO).launch {
            try {
                val startTimeLog = System.currentTimeMillis()
                val url = URL(epgUrl)
                val conn = url.openConnection() as HttpURLConnection
                conn.connectTimeout = 15000
                conn.readTimeout = 60000
                conn.requestMethod = "GET"
                
                conn.connect()
                android.util.Log.i("DataEngine", "[EPG] HTTP Response: ${conn.responseCode}")
                if (conn.responseCode != HttpURLConnection.HTTP_OK) {
                    result(false, "HTTP Error: ${conn.responseCode}")
                    return@launch
                }

                val db = dbHelper.writableDatabase
                // Enable WAL mode for better concurrency
                db.rawQuery("PRAGMA journal_mode=WAL", null).close()
                
                val batchSize = 1000
                var totalInserted = 0
                
                var insertProg: android.database.sqlite.SQLiteStatement? = null
                var insertDisp: android.database.sqlite.SQLiteStatement? = null
                
                db.beginTransaction()
                try {
                    if (clearOld) {
                        db.execSQL("DELETE FROM epg_programmes")
                        db.execSQL("DELETE FROM epg_display_names")
                    }
                    insertProg = db.compileStatement("INSERT INTO epg_programmes (channelId, title, desc, startTime, endTime) VALUES (?, ?, ?, ?, ?)")
                    insertDisp = db.compileStatement("INSERT OR IGNORE INTO epg_display_names (displayName, channelId) VALUES (?, ?)")

                    val rawStream = java.io.BufferedInputStream(conn.inputStream)
                    rawStream.mark(2)
                    val byte1 = rawStream.read()
                    val byte2 = rawStream.read()
                    rawStream.reset()

                    val isGzip = (byte1 == 31 && byte2 == 139) || 
                                 "gzip".equals(conn.contentEncoding, ignoreCase = true) || 
                                 epgUrl.endsWith(".gz")

                    val inputStream: InputStream = if (isGzip) GZIPInputStream(rawStream) else rawStream

                    inputStream.use { stream ->
                        val factory = XmlPullParserFactory.newInstance()
                        val parser = factory.newPullParser()
                        parser.setInput(stream, "UTF-8")

                        val now = System.currentTimeMillis()
                        val cutoffOld = now - (2 * 3600 * 1000)
                        val cutoffNew = now + (12 * 3600 * 1000)
                        val maxPerChannel = 10
                        val countMap = HashMap<String, Int>()

                        var eventType = parser.eventType
                        var channelId: String? = null
                        var start: String? = null
                        var stop: String? = null
                        var title: String? = null
                        var desc: String? = null
                        var batchCounter = 0
                        
                        var currentChannelId: String? = null
                        var inDisplayName = false
                        var inTitle = false
                        var inDesc = false

                        try {
                            while (eventType != XmlPullParser.END_DOCUMENT) {
                                when (eventType) {
                                    XmlPullParser.START_TAG -> {
                                        val name = parser.name
                                        if (name == "channel") {
                                            currentChannelId = parser.getAttributeValue(null, "id")
                                            inDisplayName = false
                                        } else if (name == "display-name" && currentChannelId != null) {
                                            inDisplayName = true
                                        } else if (name == "programme") {
                                            currentChannelId = null
                                            inDisplayName = false
                                            channelId = parser.getAttributeValue(null, "channel")
                                            start = parser.getAttributeValue(null, "start")
                                            stop = parser.getAttributeValue(null, "stop")
                                            title = ""
                                            desc = ""
                                            inTitle = false
                                            inDesc = false
                                        } else if (name == "title" && title != null) {
                                            inTitle = true
                                        } else if (name == "desc" && desc != null) {
                                            inDesc = true
                                        }
                                    }
                                    XmlPullParser.TEXT -> {
                                        if (inDisplayName) {
                                            val dname = parser.text.trim()
                                            if (dname.isNotEmpty() && currentChannelId != null) {
                                                val norm = normaliseName(dname)
                                                if (norm.isNotEmpty()) {
                                                    insertDisp?.bindString(1, norm)
                                                    insertDisp?.bindString(2, currentChannelId)
                                                    insertDisp?.executeInsert()
                                                }
                                            }
                                        }
                                        if (inTitle) title += parser.text
                                        if (inDesc) desc += parser.text
                                    }
                                    XmlPullParser.END_TAG -> {
                                        val name = parser.name
                                        when (name) {
                                            "display-name" -> inDisplayName = false
                                            "channel" -> { currentChannelId = null; inDisplayName = false }
                                            "title" -> inTitle = false
                                            "desc" -> inDesc = false
                                            "programme" -> {
                                                if (channelId != null && start != null && stop != null) {
                                                    val startTime = parseEpgDate(start)
                                                    val endTime = parseEpgDate(stop)
                                                    if (startTime != null && endTime != null && endTime > cutoffOld && startTime < cutoffNew) {
                                                        val cCount = countMap[channelId] ?: 0
                                                        if (cCount < maxPerChannel) {
                                                            insertProg?.bindString(1, channelId)
                                                            insertProg?.bindString(2, title ?: "")
                                                            insertProg?.bindString(3, desc ?: "")
                                                            insertProg?.bindLong(4, startTime)
                                                            insertProg?.bindLong(5, endTime)
                                                            insertProg?.executeInsert()
                                                            countMap[channelId] = cCount + 1
                                                            batchCounter++
                                                            totalInserted++
                                                            
                                                            // Batch commit every 1000 records to prevent long transactions
                                                            if (batchCounter >= batchSize) {
                                                                db.setTransactionSuccessful()
                                                                db.endTransaction()
                                                                // Close old prepared statements before restarting transaction
                                                                try { insertProg?.close() } catch (e: Exception) { }
                                                                try { insertDisp?.close() } catch (e: Exception) { }
                                                                // Start new transaction and re-compile statements
                                                                db.beginTransaction()
                                                                insertProg = db.compileStatement("INSERT INTO epg_programmes (channelId, title, desc, startTime, endTime) VALUES (?, ?, ?, ?, ?)")
                                                                insertDisp = db.compileStatement("INSERT OR IGNORE INTO epg_display_names (displayName, channelId) VALUES (?, ?)")
                                                                batchCounter = 0
                                                                android.util.Log.d("DataEngine", "[EPG] Batch commit: $totalInserted records so far")
                                                            }
                                                        }
                                                    }
                                                }
                                                channelId = null; start = null; stop = null; title = null; desc = null
                                            }
                                        }
                                    }
                                }
                                eventType = parser.next()
                            }
                        } catch (e: org.xmlpull.v1.XmlPullParserException) {
                            Log.e("DataEngine", "EPG XML Parse Error, saving partial", e)
                        } catch (e: java.io.IOException) {
                            Log.e("DataEngine", "EPG IO Error", e)
                        }
                    }
                    
                    db.setTransactionSuccessful()
                } finally {
                    // Close prepared statements to prevent native memory leak
                    try { insertProg?.close() } catch (e: Exception) { }
                    try { insertDisp?.close() } catch (e: Exception) { }
                    db.endTransaction()
                }
                
                currentProgrammeCache.clear()
                lastEpgSyncTime = System.currentTimeMillis()

                val stats = getEpgStats()
                val tP = stats["totalProgrammes"]
                val cE = stats["channelsWithEpg"]
                val dur = (System.currentTimeMillis() - startTimeLog) / 1000.0
                android.util.Log.i("DataEngine", "[EPG] Inserted $tP programmes for $cE channels")
                android.util.Log.i("DataEngine", "[EPG] Sync completed in ${String.format("%.2f", dur)} seconds")

                result(true, null)
            } catch (e: Exception) {
                android.util.Log.e("DataEngine", "[EPG] Sync error: ${e.message}")
                result(false, "EPG Sync failed: Network or parsing issue.")
            }
        }
    }

    private fun normaliseName(name: String): String {
        return name.lowercase()
            .replace(Regex("^[a-z]{2,5}[|:]\\s*"), "")
            .replace(Regex("\\s*(fhd|uhd|4k|hd|sd|720p|1080p)\\s*$"), "")
            .replace(Regex("\\s*\\[.*?]\\s*"), "")
            .replace(Regex("\\s*\\(.*?\\)\\s*"), "")
            .replace("&", "and")
            .replace("+", "plus")
            .replace(Regex("[^a-z0-9]"), "")
            .trim()
    }

    private fun parseEpgDate(dateStr: String): Long? {
        try {
            val trimmed = dateStr.trim()
            val parts = trimmed.split(" ")
            val clean = parts[0]
            if (clean.length < 14) return null
            val year = clean.substring(0, 4).toInt()
            val month = clean.substring(4, 6).toInt() - 1
            val day = clean.substring(6, 8).toInt()
            val hour = clean.substring(8, 10).toInt()
            val minute = clean.substring(10, 12).toInt()
            val second = clean.substring(12, 14).toInt()

            val cal = java.util.Calendar.getInstance(java.util.TimeZone.getTimeZone("UTC"))
            cal.set(year, month, day, hour, minute, second)
            cal.set(java.util.Calendar.MILLISECOND, 0)

            var time = cal.timeInMillis
            if (parts.size > 1) {
                val tz = parts[1]
                // Handle "Z" suffix (UTC)
                if (tz == "Z" || tz.uppercase() == "Z") {
                    // Already UTC, no adjustment needed
                } else if (tz.length == 5 && (tz[0] == '+' || tz[0] == '-')) {
                    val sign = if (tz[0] == '+') -1 else 1
                    val tzHour = tz.substring(1, 3).toIntOrNull() ?: 0
                    val tzMin = tz.substring(3, 5).toIntOrNull() ?: 0
                    time += (tzHour * 3600000 + tzMin * 60000) * sign
                }
            }
            return time
        } catch(e: Exception) { return null }
    }

    private fun processCategories(rawList: List<String>, isLive: Boolean): List<String> {
        val normalizedMap = mutableMapOf<String, String>()

        for (cat in rawList) {
            val upper = cat.uppercase()
            if (upper == "ALL CHANNELS" || upper == "ALL" || upper == "FAVORITES" || upper == "FAVOURITES") {
                continue
            }

            var norm = cat.lowercase()
            // Remove common country codes
            norm = norm.replace(Regex("^([a-z]{2,3})[|: \\-]+"), "")
            // Remove [] and () and their contents
            norm = norm.replace(Regex("\\[.*?]"), "")
            norm = norm.replace(Regex("\\(.*?\\)"), "")
            // Remove special characters, keep letters, numbers, spaces
            norm = norm.replace(Regex("[^a-z0-9\\s]"), "").trim()

            if (norm.isEmpty()) norm = cat.trim()

            if (normalizedMap.containsKey(norm)) {
                val existing = normalizedMap[norm]!!
                // Keep the shorter/cleaner one
                if (cat.length < existing.length) {
                    normalizedMap[norm] = cat
                }
            } else {
                normalizedMap[norm] = cat
            }
        }

        val sortedCleanCats = normalizedMap.values.sortedWith(String.CASE_INSENSITIVE_ORDER)

        val result = mutableListOf<String>()
        val allStr = if (isLive) "All Channels" else "ALL"
        val favStr = if (isLive) "Favorites" else "FAVOURITES"

        // Rule 1 & 3: Pin ALL and FAVOURITES always at the top
        result.add(allStr)
        result.add(favStr)

        // Rule 2 & 3: Sorted remaining categories alphabetically after deduplication
        result.addAll(sortedCleanCats)

        return result.distinct()
    }
}