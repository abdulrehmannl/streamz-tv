package com.streamztv.app.native_pages

/** Sealed class representing a category row in the horizontal chip bar */
sealed class CatListItem {
    abstract val itemKey: String
    abstract val displayName: String
    abstract val displayCount: Int

    data class Fixed(
        override val itemKey: String,
        override val displayName: String,
        override val displayCount: Int
    ) : CatListItem()

    data class Dynamic(val cat: CategoryItem) : CatListItem() {
        override val itemKey: String get() = cat.categoryId
        override val displayName: String get() = cat.categoryName
        override val displayCount: Int get() = cat.count
    }
}

/** Raw category from Xtream Codes API */
data class CategoryItem(
    val categoryId: String = "",
    val categoryName: String = "",
    var count: Int = 0
)
