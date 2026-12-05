//
//  AIRMapSnapshot.h
//  AirMaps
//
//  Created by Hein Rutjes on 26/09/16.
//  Copyright © 2016 Christopher. All rights reserved.
//

#ifndef AIRMapSnapshot_h
#define AIRMapSnapshot_h

#import <MapKit/MapKit.h>

@protocol AIRMapSnapshot <NSObject>
@optional
- (void) drawToSnapshot:(MKMapSnapshot *) snapshot context:(CGContextRef) context;
@end

static inline void AIRMapDrawPathToSnapshot(MKOverlayPathRenderer *renderer,
                                            MKMapSnapshot *snapshot,
                                            CGContextRef context)
{
    CGPathRef path = renderer.path;
    if (!path) return;

    MKMapRect bounds = renderer.overlay.boundingMapRect;
    MKMapPoint south = MKMapPointMake(bounds.origin.x, MKMapRectGetMaxY(bounds));
    CGPoint origin = [snapshot pointForCoordinate:MKCoordinateForMapPoint(bounds.origin)];
    CGPoint bottom = [snapshot pointForCoordinate:MKCoordinateForMapPoint(south)];
    MKZoomScale scale = (bottom.y - origin.y) / bounds.size.height;
    if (!isfinite(scale) || scale <= 0) return;

    // Map the renderer's local map points into the north-up region snapshot.
    CGPoint rendererOrigin = [renderer pointForMapPoint:bounds.origin];
    CGContextSaveGState(context);
    CGContextTranslateCTM(context, origin.x, origin.y);
    CGContextScaleCTM(context, scale, scale);
    CGContextTranslateCTM(context, -rendererOrigin.x, -rendererOrigin.y);
    MKZoomScale pixelScale = scale * snapshot.image.scale;
    if (renderer.fillColor) {
        [renderer applyFillPropertiesToContext:context atZoomScale:pixelScale];
        [renderer fillPath:path inContext:context];
    }
    if (renderer.strokeColor) {
        [renderer applyStrokePropertiesToContext:context atZoomScale:pixelScale];
        [renderer strokePath:path inContext:context];
    }
    CGContextRestoreGState(context);
}

#endif /* AIRMapSnapshot_h */
