package com.rnmaps.maps

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MarkerHitTestTest {
    @Test
    fun `close to several small markers, a tap goes to the icon under the finger or else the closest`() {
        val candidates = listOf(
            MarkerHitTest.Candidate("left", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 10f), 0f),
            MarkerHitTest.Candidate("right", MarkerHitTest.IconArea.exact(20f, 0f, 30f, 10f), 1f),
        )

        // Within the 2dp around the left icon, though the right one has a
        // higher zIndex
        assertEquals("left", MarkerHitTest.findTappedMarker(candidates, tapAt(11f, 5f, markerPickedByGoogle = "right")))
        // Outside both icons, 4dp from the left one and 6dp from the right one
        assertEquals("left", MarkerHitTest.findTappedMarker(candidates, tapAt(14f, 5f, markerPickedByGoogle = "right")))
        // As far from both icons, so the higher zIndex wins
        assertEquals("right", MarkerHitTest.findTappedMarker(candidates, tapAt(15f, 5f, markerPickedByGoogle = "left")))
    }

    @Test
    fun `tap targets are at least 32dp, and a tap outside them is a map press`() {
        val candidates = listOf(
            // Its tap target goes from -11 to 21dp
            MarkerHitTest.Candidate("small", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 10f), 0f),
            // Already bigger than 32dp, so it only gets 2dp on each side
            MarkerHitTest.Candidate("big", MarkerHitTest.IconArea.exact(200f, 0f, 260f, 60f), 0f),
        )

        assertEquals("small", MarkerHitTest.findTappedMarker(candidates, tapAt(20f, 5f, markerPickedByGoogle = "small")))
        assertNull(MarkerHitTest.findTappedMarker(candidates, tapAt(22f, 5f, markerPickedByGoogle = "small")))
        assertEquals("big", MarkerHitTest.findTappedMarker(candidates, tapAt(261f, 30f, markerPickedByGoogle = "big")))
        assertNull(MarkerHitTest.findTappedMarker(candidates, tapAt(263f, 30f, markerPickedByGoogle = "big")))
    }

    @Test
    fun `sizes scale with the screen density`() {
        val candidates = listOf(
            MarkerHitTest.Candidate("small", MarkerHitTest.IconArea.exact(0f, 0f, 20f, 20f), 0f),
        )

        // At 2px per dp, the tap target goes from -22 to 42px
        assertEquals("small", MarkerHitTest.findTappedMarker(candidates, tapAt(41f, 10f, "small", pixelsPerDp = 2f)))
        assertNull(MarkerHitTest.findTappedMarker(candidates, tapAt(43f, 10f, "small", pixelsPerDp = 2f)))
    }

    @Test
    fun `repeated taps cycle through overlapping markers and wrap around`() {
        val candidates = listOf(
            MarkerHitTest.Candidate("back", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 10f), 0f),
            // Highest zIndex
            MarkerHitTest.Candidate("front", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 10f), 1f),
            // Same zIndex as "back", but lower on screen
            MarkerHitTest.Candidate("middle", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 20f), 0f),
        )

        val tappedMarkers = mutableListOf<String?>()
        var lastTappedMarker: String? = null
        repeat(4) {
            lastTappedMarker = MarkerHitTest.findTappedMarker(
                candidates,
                tapAt(5f, 5f, markerPickedByGoogle = "back", lastTappedMarker = lastTappedMarker),
            )
            tappedMarkers.add(lastTappedMarker)
        }

        assertEquals(listOf("front", "middle", "back", "front"), tappedMarkers)
    }

    @Test
    fun `falls back to Google's pick when a default pin might be involved`() {
        val candidates = listOf(
            MarkerHitTest.Candidate("icon", MarkerHitTest.IconArea.exact(0f, 0f, 10f, 10f), 0f),
            // We only know roughly where Google's default pin is on screen
            MarkerHitTest.Candidate("defaultPin", MarkerHitTest.IconArea.approximate(100f, 0f, 40f), 0f),
        )

        // Google picked the default pin, even though the tap is on the icon
        assertEquals(
            "defaultPin",
            MarkerHitTest.findTappedMarker(candidates, tapAt(5f, 5f, markerPickedByGoogle = "defaultPin")),
        )
        // Missed the icon, but it's close to the default pin, so it isn't
        // clearly a map press
        assertEquals(
            "icon",
            MarkerHitTest.findTappedMarker(candidates, tapAt(50f, 5f, markerPickedByGoogle = "icon")),
        )
        // Missed the icon, and the default pin is far away
        assertNull(MarkerHitTest.findTappedMarker(candidates, tapAt(-25f, 5f, markerPickedByGoogle = "icon")))
    }

    private fun tapAt(
        x: Float,
        y: Float,
        markerPickedByGoogle: String,
        lastTappedMarker: String? = null,
        pixelsPerDp: Float = 1f,
    ) = MarkerHitTest.Tap(x, y, pixelsPerDp, markerPickedByGoogle, lastTappedMarker)
}
