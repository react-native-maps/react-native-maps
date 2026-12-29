package com.rnmaps.maps;

/**
 * Where a MapMarker is on its way onto or off the map.
 *
 * New markers stay hidden, and markers React removed stay on the map, until
 * MapView.swapMarkersIfReady() shows the new ones and takes the removed ones
 * off in a single frame. Without that, the map would flicker:
 * - React replaces markers, e.g. when clusters change. The old ones would
 *   leave before the new ones had drawn their icons, leaving a gap.
 * - React moves a marker in the children order by removing it and adding it
 *   back. That would make a new Google marker, which blinks while it draws.
 * - A new marker would show Google's red default pin until its icon draws.
 *
 *        OFF_MAP  <-------------------------------+
 *           |                                     |
 *           |  addToMap()                         |
 *           v                                     |
 *    WAITING_FOR_ICON                             |
 *           |                                     |  removeFromMap()
 *           |  icon drawn                         |
 *           v                                     |
 *     READY_TO_SHOW                               |
 *           |                                     |
 *           |  show()                             |
 *           v          onRemovedByReact()         |
 *         SHOWN  --------------------------->  REMOVED_BY_REACT
 *                <---------------------------
 *                     onAddedBackByReact()
 *
 * A marker that isn't SHOWN yet goes straight to OFF_MAP when React removes
 * it. So does every marker when the Google map is recreated.
 *
 * For example, when React adds a marker with a custom view:
 * 1. MapView.addFeature() calls addToMap(), which adds a hidden Google marker,
 *    and schedules a swap for after React's batch.
 * 2. In the same batch, React adds our custom view and lays it out.
 * 3. After the batch, the swap draws the icon and calls show(). Markers that
 *    React removed in the batch leave the map in the same frame.
 *
 * If an `image` is still loading in step 3, the swap waits for it, up to
 * MarkerSwapPlanner.MAX_WAIT_MS. A marker that takes longer shows up on its
 * own after its icon is ready.
 */
public enum MarkerPhase {
    /** Not on the map. New markers, and markers taken off the map. */
    OFF_MAP,
    /**
     * Hidden until its icon is drawn. Before that, Google would show its red
     * default pin.
     */
    WAITING_FOR_ICON,
    /** Hidden until MapView shows it along with the other new markers */
    READY_TO_SHOW,
    SHOWN,
    /**
     * React removed it, but MapView keeps it on the map with its last icon
     * until the markers replacing it are shown, or until the next swap if
     * nothing replaces it
     */
    REMOVED_BY_REACT,
}
