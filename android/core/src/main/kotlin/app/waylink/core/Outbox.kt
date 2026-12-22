package app.waylink.core

/**
 * What still has to go to the bike. The cluster only ever needs the newest turn and the newest status, so a newer one
 * takes the place of the one still waiting. As a plain queue, a slow link kept up to 30 old frames ahead of the current
 * one and the display ran tens of seconds behind the road (Krishna's ride, 12-22). Alerts are all kept, in order.
 */
class Outbox(private val limit: Int = 30) {
    class Item(val slot: String?, val key: String, val bytes: ByteArray)

    private val items = ArrayList<Item>()
    val isEmpty: Boolean get() = synchronized(items) { items.isEmpty() }
    val size: Int get() = synchronized(items) { items.size }

    /** [slot] names what this replaces ("tbt", "status"); null keeps every one. The place in line is kept, so nothing starves. */
    fun put(key: String, bytes: ByteArray, slot: String?) = synchronized(items) {
        val i = if (slot == null) -1 else items.indexOfFirst { it.slot == slot }
        if (i >= 0) items[i] = Item(slot, key, bytes)
        else { if (items.size >= limit) items.removeAt(0); items.add(Item(slot, key, bytes)) }
        Unit
    }

    fun next(): Item? = synchronized(items) { if (items.isEmpty()) null else items.removeAt(0) }
    fun clear() = synchronized(items) { items.clear() }
}
