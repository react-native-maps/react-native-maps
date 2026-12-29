//
//  AIRGoogleMapViewImage.m
//  AirMaps
//

#ifdef HAVE_GOOGLE_MAPS

#import "AIRGoogleMapViewImage.h"

static void displayLayerTreeIfNeeded(CALayer *layer);
static void adjustLayerForDrawing(CALayer *layer, NSMutableArray<dispatch_block_t> *undoBlocks);

UIImage *AIRGoogleMapDrawViewIntoImage(UIView *view) {
    [view layoutIfNeeded];
    // Views like text draw their contents only when UIKit is about to show
    // them. This view isn't on screen, so we ask them to draw now.
    displayLayerTreeIfNeeded(view.layer);

    // Keep Core Animation from animating the layers while we adjust them
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    // renderInContext doesn't draw everything the way the screen does. We work
    // around that by adjusting the layers, then putting them back.
    //
    // drawViewHierarchyInRect: matches the screen, but it only draws views
    // that are in a window.
    NSMutableArray<dispatch_block_t> *undoBlocks = [NSMutableArray new];
    for (CALayer *sublayer in [view.layer.sublayers copy]) {
        adjustLayerForDrawing(sublayer, undoBlocks);
    }
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:view.bounds];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [view.layer renderInContext:context.CGContext];
    }];
    for (dispatch_block_t undo in undoBlocks.reverseObjectEnumerator) {
        undo();
    }
    [CATransaction commit];
    return image;
}

static void displayLayerTreeIfNeeded(CALayer *layer) {
    [layer displayIfNeeded];
    for (CALayer *sublayer in layer.sublayers) {
        displayLayerTreeIfNeeded(sublayer);
    }
}

/**
 * Changes a layer and everything in it so that renderInContext draws them like
 * they look on screen. Running the undo blocks from last to first puts
 * everything back.
 */
static void adjustLayerForDrawing(CALayer *layer, NSMutableArray<dispatch_block_t> *undoBlocks) {
    NSArray<CALayer *> *sublayers = [layer.sublayers copy];
    for (CALayer *sublayer in sublayers) {
        adjustLayerForDrawing(sublayer, undoBlocks);
    }

    // It draws sublayers in array order and ignores zPosition. Fabric puts
    // each view's background and border in layers after its children, with a
    // negative zPosition to show them behind.
    NSArray<CALayer *> *sortedSublayers = [sublayers sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(CALayer *a, CALayer *b) {
        if (a.zPosition < b.zPosition) return NSOrderedAscending;
        if (a.zPosition > b.zPosition) return NSOrderedDescending;
        return NSOrderedSame;
    }];
    if (sublayers && ![sortedSublayers isEqualToArray:sublayers]) {
        layer.sublayers = sortedSublayers;
        [undoBlocks addObject:^{ layer.sublayers = sublayers; }];
    }

    // It skips transforms that aren't 2D. React Native's scale also scales the
    // z axis, so that includes simple ones. Without perspective, z doesn't
    // change what you see, so we drop it.
    CATransform3D transform = layer.transform;
    BOOL hasPerspective = transform.m14 != 0 || transform.m24 != 0 || transform.m44 != 1;
    if (!CATransform3DIsAffine(transform) && !hasPerspective) {
        layer.transform = CATransform3DMakeAffineTransform(
            CGAffineTransformMake(transform.m11, transform.m12, transform.m21, transform.m22, transform.m41, transform.m42));
        [undoBlocks addObject:^{ layer.transform = transform; }];
    }

    // It ignores shadowPath, and only draws the shadows of a layer's contents.
    // React Native's boxShadow is a layer with only a shadowPath. We give that
    // layer contents with the same shape, and move them far away so that only
    // their shadow shows.
    if (layer.shadowPath && layer.shadowOpacity > 0 && !layer.contents && !layer.backgroundColor && sublayers.count == 0) {
        const CGFloat distance = 10000;
        CGSize shadowOffset = layer.shadowOffset;
        CAShapeLayer *shape = [CAShapeLayer layer];
        shape.path = layer.shadowPath;
        shape.position = CGPointMake(-distance, 0);
        [layer addSublayer:shape];
        layer.shadowOffset = CGSizeMake(shadowOffset.width + distance, shadowOffset.height);
        [undoBlocks addObject:^{
            [shape removeFromSuperlayer];
            layer.shadowOffset = shadowOffset;
        }];
    }

    // When it stretches the center of an image, the pixels next to the center
    // bleed into it. React Native draws borders with different widths per side
    // like that. We stretch only the middle of the center instead.
    CGRect contentsCenter = layer.contentsCenter;
    if (layer.contents && !CGRectEqualToRect(contentsCenter, CGRectMake(0, 0, 1, 1))) {
        layer.contentsCenter = CGRectInset(contentsCenter, contentsCenter.size.width / 3, contentsCenter.size.height / 3);
        [undoBlocks addObject:^{ layer.contentsCenter = contentsCenter; }];
    }
}

#endif
