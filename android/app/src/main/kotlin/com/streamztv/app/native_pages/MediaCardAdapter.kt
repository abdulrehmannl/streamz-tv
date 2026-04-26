package com.streamztv.app.native_pages

import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import android.widget.TextView
import androidx.recyclerview.widget.DiffUtil
import androidx.recyclerview.widget.ListAdapter
import androidx.recyclerview.widget.RecyclerView
import com.bumptech.glide.Glide
import com.bumptech.glide.load.engine.DiskCacheStrategy
import com.streamztv.app.R

/**
 * MediaCard — holds all metadata available from the database so the detail page
 * can display everything immediately without waiting for a network call.
 */
data class MediaCard(
    val id: String,
    val name: String,
    val coverUrl: String,
    val rating: Double,
    val categoryName: String = "",
    // Rich metadata from DB — passed to detail page as extras
    val plot: String = "",
    val genre: String = "",
    val director: String = "",
    val cast: String = "",
    val releaseDate: String = "",
    val duration: Int = 0,          // duration in seconds (vod)
    val extension: String = "mp4"   // container extension (vod)
)

class MediaCardAdapter(
    private val cols: Int = 4,
    private val onFocus: (MediaCard, Int) -> Unit,
    private val onOpen: (MediaCard, Int) -> Unit
) : ListAdapter<MediaCard, MediaCardAdapter.VH>(DIFF) {

    private var focusedIndex = -1
    private var recyclerView: RecyclerView? = null

    fun setFocused(index: Int) {
        val old = focusedIndex
        focusedIndex = index
        applyDirectFocusRefresh(old)
        applyDirectFocusRefresh(index)
    }

    inner class VH(v: View) : RecyclerView.ViewHolder(v) {
        val image: ImageView = v.findViewById(R.id.card_image)
        val name: TextView = v.findViewById(R.id.card_name)
        val rating: TextView = v.findViewById(R.id.card_rating)
        val border: View = v.findViewById(R.id.card_border)

        fun bind(item: MediaCard, pos: Int) {
            name.text = item.name

            if (item.rating > 0) {
                rating.visibility = View.VISIBLE
                rating.text = String.format("%.1f", item.rating)
                val bg = when {
                    item.rating >= 8.0 -> 0xFF27AE60.toInt()
                    item.rating >= 6.0 -> 0xFFE67E22.toInt()
                    else -> 0xFFE53935.toInt()
                }
                val shape = android.graphics.drawable.GradientDrawable()
                shape.shape = android.graphics.drawable.GradientDrawable.RECTANGLE
                shape.cornerRadius = 8f
                shape.setColor(bg)
                rating.background = shape
            } else {
                rating.visibility = View.GONE
            }

            // Focus handle
            val isFocused = itemView.isFocused || pos == focusedIndex
            updateCardBorder(this, isFocused)
            itemView.elevation = 0f
            itemView.translationZ = 0f

            if (item.coverUrl.isNotEmpty()) {
                Glide.with(image)
                    .load(item.coverUrl)
                    .diskCacheStrategy(DiskCacheStrategy.ALL)
                    .override(340, 510)
                    .centerCrop()
                    .placeholder(R.color.surface2)
                    .error(R.drawable.ic_media_fallback)
                    .into(image)
            } else {
                image.setImageResource(R.drawable.ic_media_fallback)
            }

            itemView.isFocusable = true
            itemView.setOnFocusChangeListener { _, hasFocus ->
                val bindPos = bindingAdapterPosition
                if (bindPos != RecyclerView.NO_POSITION) {
                    if (hasFocus) {
                        focusedIndex = bindPos
                        onFocus(item, bindPos)
                    }
                    updateCardBorder(this, hasFocus || bindPos == focusedIndex)
                }
            }

            itemView.setOnClickListener { onOpen(item, pos) }
            itemView.setOnLongClickListener { onOpen(item, pos); true }
        }
    }

    override fun onAttachedToRecyclerView(recyclerView: RecyclerView) {
        super.onAttachedToRecyclerView(recyclerView)
        this.recyclerView = recyclerView
    }

    override fun onDetachedFromRecyclerView(recyclerView: RecyclerView) {
        super.onDetachedFromRecyclerView(recyclerView)
        if (this.recyclerView === recyclerView) this.recyclerView = null
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH =
        VH(LayoutInflater.from(parent.context).inflate(R.layout.item_media_card, parent, false))

    override fun onBindViewHolder(holder: VH, position: Int) =
        holder.bind(getItem(position), position)

    private fun applyDirectFocusRefresh(pos: Int) {
        if (pos < 0 || pos >= itemCount) return
        val rv = recyclerView ?: return
        val holder = rv.findViewHolderForAdapterPosition(pos) as? VH ?: return
        updateCardBorder(holder, holder.itemView.isFocused || pos == focusedIndex)
    }

    private fun updateCardBorder(holder: VH, focused: Boolean) {
        holder.border.setBackgroundResource(
            if (focused) R.drawable.bg_card_focus_outline
            else R.drawable.bg_card_normal_outline
        )
    }

    companion object {
        val DIFF = object : DiffUtil.ItemCallback<MediaCard>() {
            override fun areItemsTheSame(a: MediaCard, b: MediaCard) = a.id == b.id
            override fun areContentsTheSame(a: MediaCard, b: MediaCard) = a == b
        }
    }
}
