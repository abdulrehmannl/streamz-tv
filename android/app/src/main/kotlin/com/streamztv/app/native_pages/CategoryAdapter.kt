package com.streamztv.app.native_pages

import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.widget.TextView
import androidx.recyclerview.widget.DiffUtil
import androidx.recyclerview.widget.ListAdapter
import androidx.recyclerview.widget.RecyclerView
import com.streamztv.app.R

class CategoryAdapter(
    private val onSelect: (CatListItem, Int) -> Unit
) : ListAdapter<CatListItem, CategoryAdapter.VH>(DIFF) {

    private var selectedKey = "ALL"
    private var focusedIdx = -1

    class VH(val view: View) : RecyclerView.ViewHolder(view) {
        val tvName: TextView = view.findViewById(R.id.cat_name)
        val tvCount: TextView = view.findViewById(R.id.cat_count)
    }

    override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): VH {
        val v = LayoutInflater.from(parent.context)
            .inflate(R.layout.item_category, parent, false)
        // Prevent Android from routing native focus into list items —
        // we manage all focus state ourselves via setFocused() / setSelected().
        v.isFocusable = false
        v.isFocusableInTouchMode = false
        return VH(v)
    }

    override fun onBindViewHolder(holder: VH, position: Int) {
        val item = getItem(position)

        holder.tvName.text = item.displayName
        holder.tvCount.text = if (item.displayCount > 0) item.displayCount.toString() else ""

        val accent  = 0xFF4B9EFF.toInt()
        val textDim = 0xFF616161.toInt()

        // Count text colour — accent when selected
        holder.tvCount.setTextColor(if (item.itemKey == selectedKey) accent else textDim)

        // Click support
        holder.view.setOnClickListener { onSelect(item, position) }

        // Render text colour from single source of truth
        renderRow(holder, position)
    }

    fun setSelected(key: String) {
        val oldIdx = currentList.indexOfFirst { it.itemKey == selectedKey }
        val newIdx = currentList.indexOfFirst { it.itemKey == key }
        selectedKey = key
        if (oldIdx != -1) notifyItemChanged(oldIdx)
        if (newIdx != -1) notifyItemChanged(newIdx)
    }

    fun setFocused(idx: Int) {
        val old = focusedIdx
        focusedIdx = idx
        if (old != -1) notifyItemChanged(old)
        if (idx != -1) notifyItemChanged(idx)
    }

    private fun renderRow(holder: VH, pos: Int) {
        if (pos < 0 || pos >= currentList.size) return
        val key = getItem(pos).itemKey
        val isSel     = key == selectedKey
        val isFocused = pos == focusedIdx

        val accent       = 0xFF4B9EFF.toInt()
        val textSub      = 0xFF9E9E9E.toInt()
        val focusedWhite = android.graphics.Color.WHITE

        holder.tvName.setTextColor(
            when {
                isSel     -> accent          // Selected category: blue (Top priority)
                isFocused -> focusedWhite   // D-pad highlight: white
                else      -> textSub         // Default: grey
            }
        )
    }

    companion object {
        private val DIFF = object : DiffUtil.ItemCallback<CatListItem>() {
            override fun areItemsTheSame(a: CatListItem, b: CatListItem) = a.itemKey == b.itemKey
            override fun areContentsTheSame(a: CatListItem, b: CatListItem) = a == b
        }
    }
}
