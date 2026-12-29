package com.rnmaps.maps;

import androidx.annotation.Nullable;

import java.util.ArrayList;
import java.util.List;

/**
 * Decides which marker a tap went to, following the observed behavior of the
 * Google Maps iOS SDK so markers feel the same on both platforms.
 *
 * We mainly do this so markers have smaller tap areas. Google's Android SDK
 * makes every marker's tap area about 30dp bigger than its icon, and doesn't
 * let us change that:
 * https://issuetracker.google.com/issues/35823783
 *
 * We also cycle through overlapping markers ourselves, since Google's own
 * cycling isn't reliable: it often takes two taps to move to the next marker.
 *
 * Google still calls onMarkerClick for us, but we redo the hit test like
 * this:
 * 1. A marker is hit when a 4×4dp square around the finger overlaps its
 *    icon's rectangle. Transparent parts of the icon count.
 * 2. When several markers are hit, the one with the highest zIndex wins. For
 *    equal zIndexes, the marker lower on screen wins, since it's drawn in
 *    front.
 * 3. A repeated tap on the same overlapping markers goes to the next one
 *    after the last tapped marker, wrapping around. If an app raises the
 *    zIndex of the marker you tap, that marker comes first again, so taps
 *    alternate between two markers.
 * 4. When no icon is hit, we give small markers a tap target of at least
 *    32×32dp, and the closest icon wins. This is the one difference from iOS:
 *    it keeps small markers tappable in apps that relied on Google's bigger
 *    tap areas.
 *
 * This only does the math, with no Android calls, so we can unit test it.
 */
public final class MarkerHitTest {
    /**
     * Square around the finger, in dp, that has to overlap a marker's icon
     * for the tap to count. The Google Maps iOS SDK uses 4×4pt, so 2pt on each
     * side of the icon.
     */
    public static final float TAP_SQUARE_SIZE_DP = 4;
    /**
     * A marker's tap target is at least this wide and tall. This is a
     * compromise: small markers stay tappable, while the tap area doesn't
     * grow far beyond markers that are small on purpose.
     */
    public static final float MIN_TAP_TARGET_SIZE_DP = 32;
    /** How far outside an icon Google's own hit test still counts a tap */
    private static final float GOOGLE_TAP_PADDING_DP = 30;

    /** A marker that's visible on the map */
    public static final class Candidate<M> {
        final M marker;
        final IconArea iconArea;
        final float zIndex;

        public Candidate(M marker, IconArea iconArea, float zIndex) {
            this.marker = marker;
            this.iconArea = iconArea;
            this.zIndex = zIndex;
        }
    }

    /**
     * Where a marker's icon sits on screen, in map view pixels. We don't use
     * android.graphics.RectF, since it doesn't work in JVM unit tests.
     */
    public static final class IconArea {
        final float left;
        final float top;
        final float right;
        final float bottom;
        /**
         * True when this is exactly the icon's rectangle. False when we only
         * know that the icon is somewhere inside, e.g. for Google's default
         * pin, or a rotated icon.
         */
        final boolean isExact;

        private IconArea(float left, float top, float right, float bottom, boolean isExact) {
            this.left = left;
            this.top = top;
            this.right = right;
            this.bottom = bottom;
            this.isExact = isExact;
        }

        public static IconArea exact(float left, float top, float right, float bottom) {
            return new IconArea(left, top, right, bottom, true);
        }

        /** An icon that reaches at most `reach` pixels from its anchor */
        public static IconArea approximate(float anchorX, float anchorY, float reach) {
            return new IconArea(anchorX - reach, anchorY - reach, anchorX + reach, anchorY + reach, false);
        }

        /** Whether the point is inside after growing every side by `padding` */
        boolean contains(float x, float y, float padding) {
            return isWithin(x, y, padding, padding);
        }

        /** Whether the point is inside after growing to at least `minSize` */
        boolean containsWithMinSize(float x, float y, float minSize) {
            return isWithin(
                    x,
                    y,
                    Math.max(0, (minSize - (right - left)) / 2),
                    Math.max(0, (minSize - (bottom - top)) / 2));
        }

        private boolean isWithin(float x, float y, float paddingX, float paddingY) {
            return x >= left - paddingX && x < right + paddingX
                    && y >= top - paddingY && y < bottom + paddingY;
        }

        /** Distance from the point to the closest edge, or 0 inside */
        double distanceTo(float x, float y) {
            float distanceX = Math.max(0, Math.max(left - x, x - right));
            float distanceY = Math.max(0, Math.max(top - y, y - bottom));
            return Math.hypot(distanceX, distanceY);
        }
    }

    /** Where a tap landed, and which markers might come into play */
    public static final class Tap<M> {
        final float x;
        final float y;
        final float pixelsPerDp;
        /** The marker Google's own hit test picked for this tap */
        final M markerPickedByGoogle;
        /** The marker our last tap went to, or null after a map press */
        @Nullable
        final M lastTappedMarker;

        public Tap(float x, float y, float pixelsPerDp, M markerPickedByGoogle, @Nullable M lastTappedMarker) {
            this.x = x;
            this.y = y;
            this.pixelsPerDp = pixelsPerDp;
            this.markerPickedByGoogle = markerPickedByGoogle;
            this.lastTappedMarker = lastTappedMarker;
        }
    }

    private MarkerHitTest() {
        throw new AssertionError("MarkerHitTest only has static methods");
    }

    /**
     * Returns the marker the tap went to, or null when it missed every marker
     * and should count as a tap on the map.
     *
     * We only know roughly where some icons are, like Google's default pin. We
     * go with Google's pick, the same as without this hit test, when:
     * - Google picked one of those markers
     * - The tap missed every other marker, but one of those is near the tap
     */
    @Nullable
    public static <M> M findTappedMarker(List<Candidate<M>> candidates, Tap<M> tap) {
        List<Candidate<M>> exactCandidates = new ArrayList<>();
        boolean isInexactMarkerNearby = false;
        for (Candidate<M> candidate : candidates) {
            if (candidate.iconArea.isExact) {
                exactCandidates.add(candidate);
                continue;
            }
            if (candidate.marker == tap.markerPickedByGoogle) {
                return tap.markerPickedByGoogle;
            }
            if (candidate.iconArea.contains(tap.x, tap.y, GOOGLE_TAP_PADDING_DP * tap.pixelsPerDp)) {
                isInexactMarkerNearby = true;
            }
        }

        M markerUnderFinger = findMarkerUnderFinger(exactCandidates, tap);
        if (markerUnderFinger != null) {
            return markerUnderFinger;
        }
        M closestMarker = findClosestMarker(exactCandidates, tap);
        if (closestMarker != null) {
            return closestMarker;
        }
        return isInexactMarkerNearby ? tap.markerPickedByGoogle : null;
    }

    /** Rules 1 to 3 of the class comment. Null when the tap hit no icon. */
    @Nullable
    private static <M> M findMarkerUnderFinger(List<Candidate<M>> candidates, Tap<M> tap) {
        // Growing each icon by half the square on every side is the same as
        // checking whether the square overlaps the icon
        float padding = TAP_SQUARE_SIZE_DP * tap.pixelsPerDp / 2;
        List<Candidate<M>> hits = new ArrayList<>();
        for (Candidate<M> candidate : candidates) {
            if (candidate.iconArea.contains(tap.x, tap.y, padding)) {
                hits.add(candidate);
            }
        }
        if (hits.isEmpty()) {
            return null;
        }

        // The marker drawn in front comes first
        hits.sort((a, b) -> {
            // Highest zIndex first
            int byZIndex = Float.compare(b.zIndex, a.zIndex);
            // Then lowest on screen first
            return byZIndex != 0 ? byZIndex : Float.compare(b.iconArea.bottom, a.iconArea.bottom);
        });

        // When the last tapped marker wasn't hit this time, lastTappedIndex is
        // -1, so we start from the front marker
        int lastTappedIndex = -1;
        for (int i = 0; i < hits.size(); i++) {
            if (hits.get(i).marker == tap.lastTappedMarker) {
                lastTappedIndex = i;
                break;
            }
        }
        return hits.get((lastTappedIndex + 1) % hits.size()).marker;
    }

    /**
     * Rule 4 of the class comment. Null when the tap is outside every marker's
     * minimum tap target.
     */
    @Nullable
    private static <M> M findClosestMarker(List<Candidate<M>> candidates, Tap<M> tap) {
        Candidate<M> closest = null;
        double closestDistance = 0;
        for (Candidate<M> candidate : candidates) {
            if (!candidate.iconArea.containsWithMinSize(
                    tap.x, tap.y, MIN_TAP_TARGET_SIZE_DP * tap.pixelsPerDp)) {
                continue;
            }
            double distance = candidate.iconArea.distanceTo(tap.x, tap.y);
            if (closest == null
                    || distance < closestDistance
                    || (distance == closestDistance && candidate.zIndex > closest.zIndex)) {
                closest = candidate;
                closestDistance = distance;
            }
        }
        return closest == null ? null : closest.marker;
    }
}
