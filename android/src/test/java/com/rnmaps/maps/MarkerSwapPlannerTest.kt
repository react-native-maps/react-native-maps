package com.rnmaps.maps

import org.junit.Assert.assertEquals
import org.junit.Test

class MarkerSwapPlannerTest {
    @Test
    fun `waits for a new icon until the oldest change has waited the max`() {
        val markers = listOf(
            FakePendingMarker(MarkerPhase.REMOVED_BY_REACT, swapWaitStartMs = 1000),
            FakePendingMarker(MarkerPhase.WAITING_FOR_ICON, swapWaitStartMs = 1100),
        )

        assertEquals(1000 + MarkerSwapPlanner.MAX_WAIT_MS, MarkerSwapPlanner.getSwapTimeMs(markers, 1100))
    }

    @Test
    fun `a marker whose icon is late doesn't affect later swaps`() {
        val nowMs = 1000 + 2 * MarkerSwapPlanner.MAX_WAIT_MS
        val markers = listOf(
            // Its icon never drew, so it's late
            FakePendingMarker(MarkerPhase.WAITING_FOR_ICON, swapWaitStartMs = 1000),
            // React replaced a marker later, and the new one's icon is ready
            FakePendingMarker(MarkerPhase.REMOVED_BY_REACT, swapWaitStartMs = nowMs),
            FakePendingMarker(MarkerPhase.READY_TO_SHOW, swapWaitStartMs = nowMs),
        )

        // Nothing is waiting on time, so we swap now
        assertEquals(nowMs, MarkerSwapPlanner.getSwapTimeMs(markers, nowMs))

        // Another new marker still gets the full wait to draw its icon
        val newMarker = FakePendingMarker(MarkerPhase.WAITING_FOR_ICON, swapWaitStartMs = nowMs)
        assertEquals(
            nowMs + MarkerSwapPlanner.MAX_WAIT_MS,
            MarkerSwapPlanner.getSwapTimeMs(markers + newMarker, nowMs),
        )
    }

    private class FakePendingMarker(
        private val phase: MarkerPhase,
        private val swapWaitStartMs: Long,
    ) : MarkerSwapPlanner.PendingMarker {
        override fun getPhase() = phase

        override fun getSwapWaitStartMs() = swapWaitStartMs
    }
}
