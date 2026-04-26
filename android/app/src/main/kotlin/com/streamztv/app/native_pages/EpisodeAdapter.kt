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

class EpisodeAdapter(
    private val onFocus: (EpisodeItem, Int) -> Unit,
    private val onOpen: (EpisodeItem, Int) -> Unit
) : ListAdapter<EpisodeItem, EpisodeAdapter.VH>(DIFF) {

    private var focusedIndex = -1
    private var recyclerView: RecyclerView? = null

    fun setFocused(index: Int) {
        val old = focusedIndex
        focusedIndex = index
        applyDirectFocusRefresh(old)
        applyDirectFocusRefresh(index)
    }

    inner class VH(v: View) : RecyclerView.ViewHolder(v) {
        val thumbnail: ImageView = v.findViewById(R.id.ep_thumbnail)
        val tvNum: TextView = v.findViewById(R.id.ep_number)
        val tvTitle: TextView = v.findViewById(R.id.ep_title)

        fun bind(item: EpisodeItem, pos: Int) {
            val focused = pos == focusedIndex
            tvNum.text = "E${item.episodeNum}"
            tvTitle.text = item.title.ifEmpty { "Episode ${item.episodeNum}" }

            // Load episode thumbnail if available, otherwise show placeholder
            if (item.coverUrl.isNotEmpty()) {
                Glide.with(thumbnail)
                    .load(item.coverUrl)
                    .diskCacheStrategy(DiskCacheStrategy.ALL)
                    .override(320, 180)
                    .centerCrop()
                    .placeholder(R.color.surface2)
                    .error(R.color.surface2)
                    .into(thumbnail)
            } else {
                thumbnail.setImageDrawable(null)
                thumbnail.setBackgroundColor(0xFF1E1E1E.toInt())
            }

            itemView.isSelected = focused

            itemView.setOnClickListener { onOpen(item, pos) }
            itemView.setOnLongClickListener { onOpen(item, pos); true }
            itemView.setOnFocusChangeListener { _, hasFocus ->
                val bindPos = bindingAdapterPosition
                if (bindPos != RecyclerView.NO_POSITION && hasFocus) {
                    focusedIndex = bindPos
                }
                itemView.isSelected = hasFocus || bindPos == focusedIndex
            }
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
        VH(LayoutInflater.from(parent.context).inflate(R.layout.item_episode, parent, false))

    override fun onBindViewHolder(holder: VH, position: Int) =
        holder.bind(getItem(position), position)

    private fun applyDirectFocusRefresh(pos: Int) {
        if (pos < 0 || pos >= itemCount) return
        val rv = recyclerView ?: return
        val holder = rv.findViewHolderForAdapterPosition(pos) ?: return
        holder.itemView.isSelected = holder.itemView.isFocused || pos == focusedIndex
    }

    companion object {
        val DIFF = object : DiffUtil.ItemCallback<EpisodeItem>() {
            override fun areItemsTheSame(a: EpisodeItem, b: EpisodeItem) = a.id == b.id
            override fun areContentsTheSame(a: EpisodeItem, b: EpisodeItem) = a == b
        }
    }
}
