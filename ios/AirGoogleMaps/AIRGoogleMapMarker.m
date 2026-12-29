//
//  AIRGoogleMapMarker.m
//  AirMaps
//
//  Created by Gil Birman on 9/2/16.
//

#ifdef HAVE_GOOGLE_MAPS

#import "AIRGoogleMapMarker.h"
#import <GoogleMaps/GoogleMaps.h>
#import <React/RCTBridge.h>
#import <React/RCTBridge+Private.h>
#import <React/RCTImageLoaderProtocol.h>
#import <React/RCTUtils.h>
#import <React/UIView+React.h>
#import <React/RCTAnimatedImage.h>
#import "AIRGMSMarker.h"
#import "AIRGoogleMapCallout.h"
#import "AIRGoogleMapViewImage.h"
#import "AIRDummyView.h"

/** Identifies our observers of the images in our icon */
static void *iconImageObserverContext = &iconImageObserverContext;

/** Whether an image has several frames that its image view plays, like a GIF */
static BOOL isAnimatedImage(UIImage *image) {
    // UIKit's own animated images, e.g. from animatedImageWithImages:
    if (image.images.count > 1) return YES;
    // React Native's GIFs. SDWebImage's animated images, which other image
    // libraries use, have this method too.
    return [image respondsToSelector:@selector(animatedImageFrameCount)] &&
        ((id<RCTAnimatedImage>)image).animatedImageFrameCount > 1;
}

CGRect unionRect(CGRect a, CGRect b) {
    return CGRectMake(
                      MIN(a.origin.x, b.origin.x),
                      MIN(a.origin.y, b.origin.y),
                      MAX(a.size.width, b.size.width),
                      MAX(a.size.height, b.size.height));
}

@interface AIRGoogleMapMarker ()
@end

@implementation AIRGoogleMapMarker {
    RCTImageLoaderCancellationBlock _reloadImageCancellationBlock;
    RCTBubblingEventBlock _onPress;
    RCTDirectEventBlock _onSelect;
    RCTDirectEventBlock _onDeselect;
    __weak UIImageView *_iconImageView;
    UIImage *_iconImage;
    UIView *_iconView;
    UIColor *_pinColor;
    CLLocationCoordinate2D _coordinates;
    CLLocationDegrees _rotation;
    BOOL _tracksInfoWindowChanges;
    BOOL _tracksViewChanges;
    BOOL _tracksViewAnimations;
    /**
     * Whether the icon Google has is out of date, whichever views the current
     * mounting transaction changed. For example, Fabric resized us, or an
     * image in our icon finished loading.
     */
    BOOL _needsRedraw;
    /**
     * React tags of the views in our icon as of the last redraw, so we can
     * tell whether a mounting transaction touched them
     */
    NSSet<NSNumber *> *_iconViewTags;
    /** Image views in our icon that we observe, to redraw when they load */
    NSSet<UIImageView *> *_observedImageViews;
    /** The ones of those that are playing an animated image, like a GIF */
    NSMutableSet<UIImageView *> *_animatedImageViews;
    BOOL _draggable;
    BOOL _tappable;
    BOOL _flat;
    double _opacity;
    NSString* _identifier;
    NSString* _title;
    NSString* _subtitle;

}

- (instancetype)init
{
    if ((self = [super init])) {
        _tracksViewChanges = true;
        _tracksInfoWindowChanges = false;
        _tappable = true;
        _opacity = 1.0;
        _animatedImageViews = [NSMutableSet new];
    }
    return self;
}

- (void)dealloc {
    [self observeImageViews:[NSSet new]];
}

- (void)layoutSubviews {
    float width = 0;
    float height = 0;

    for (UIView *v in [_iconView subviews]) {

        float fw = v.frame.origin.x + v.frame.size.width;
        float fh = v.frame.origin.y + v.frame.size.height;

        width = MAX(fw, width);
        height = MAX(fh, height);
    }

    [_iconView setFrame:CGRectMake(0, 0, width, height)];
}


- (UIView *) iconView
{
    return _iconView;
}

- (void) didUpdateReactSubviews
{
    [super didUpdateReactSubviews];
    if (_iconView){
        [_iconView setFrame:self.frame];
    }
}

- (void) didInsertInMap:(AIRGoogleMap *) map
{
    // React moved us, and we're still on this map. See markersPendingRemoval.
    if (_realMarker.map == map) return;
    _realMarker = [AIRGMSMarker new];
    _realMarker.fakeMarker = self;
    _realMarker.tracksViewChanges = [self letsGoogleRenderViews] && _tracksViewChanges;
    _realMarker.tracksInfoWindowChanges = _tracksInfoWindowChanges;

    [_realMarker setPosition:_coordinates];
    // This Google marker is new, so it doesn't have an image of our views yet
    _needsRedraw = YES;
    if ([self letsGoogleRenderViews]){
        [_realMarker setIconView:_iconView];
    }
    if (_rotation != 0){
        [_realMarker setRotation:_rotation];
    }
    if (_identifier){
        [_realMarker setIdentifier:_identifier];
    }
    if (_title){
        [_realMarker setTitle:_title];
    }
    if (_subtitle){
        [_realMarker setSnippet:_subtitle];
    }
    if (!CGPointEqualToPoint(_anchor, CGPointZero)){
        [_realMarker setGroundAnchor:_anchor];
    }
    if (!CGPointEqualToPoint(_calloutAnchor, CGPointZero)){
        [_realMarker setInfoWindowAnchor:_calloutAnchor];
    }
    if (_flat){
        [_realMarker setFlat:_flat];
    }
    if (_draggable){
        [_realMarker setDraggable:_draggable];
    }
    [_realMarker setTappable:_tappable];
    [self updateIconWithoutViews];
    if (_opacity != 1.0){
        [_realMarker setOpacity:_opacity];
    }
    if (_onSelect){
        [_realMarker setOnSelect:_onSelect];
    }
    if (_onDeselect){
        [_realMarker setOnDeselect:_onDeselect];
    }
    if (_onPress){
        [_realMarker setOnPress:_onPress];
    }
    if (_zIndex){
        [_realMarker setZIndex:_zIndex];
    }
    [_realMarker setMap:map];
}

- (void)iconViewInsertSubview:(UIView*)subview atIndex:(NSInteger)atIndex {
    if (!_iconView){
        _iconView = [[UIView alloc] init];
    }
    if ([self letsGoogleRenderViews] && !_realMarker.iconView) {
        _realMarker.iconView = _iconView;
    }
    [_iconView insertSubview:subview atIndex:atIndex];
}

- (void)insertReactSubview:(id<RCTComponent>)subview atIndex:(NSInteger)atIndex {
    if ([subview isKindOfClass:[AIRGoogleMapCallout class]]) {
        self.calloutView = (AIRGoogleMapCallout *)subview;
    } else { // a child view of the marker
        [self iconViewInsertSubview:(UIView*)subview atIndex:atIndex+1];
        [self setNeedsRedrawIfTracking];
    }
    AIRDummyView *dummySubview = [[AIRDummyView alloc] initWithView:(UIView *)subview];
    [super insertReactSubview:(UIView*)dummySubview atIndex:atIndex];
}

- (void)removeReactSubview:(id<RCTComponent>)dummySubview {
    UIView *subview = [dummySubview isKindOfClass:[AIRDummyView class]] ? ((AIRDummyView *)dummySubview).view : (UIView *)dummySubview;

    if ([subview isKindOfClass:[AIRGoogleMapCallout class]]) {
        self.calloutView = nil;
    } else {
        [subview removeFromSuperview];
        [self setNeedsRedrawIfTracking];
    }
    [super removeReactSubview:(UIView*)dummySubview];
}

- (void)showCalloutView {
    [_realMarker.map setSelectedMarker:_realMarker];
}

- (void)hideCalloutView {
    [_realMarker.map setSelectedMarker:Nil];
}

- (void)redraw {
    _needsRedraw = NO;
    if (!_iconView || !_realMarker) return;
    [self trackIconViews];

    if ([self letsGoogleRenderViews]) {
        // If we gave Google an image until now, both of these change
        _realMarker.iconView = _iconView;
        _realMarker.tracksViewChanges = _tracksViewChanges;
        [self redrawWithGoogle];
        return;
    }

    // We draw our views into an image ourselves and give Google that, instead
    // of letting Google render them with its own tracksViewChanges:
    // 1. Google re-renders a tracking marker's views every frame, even when
    //    nothing changed. We only draw after they change.
    // 2. With version 9.4.0 of Google's SDK, we saw markers disappear for a
    //    few frames before Google first shows their views. They show up right
    //    away when we give Google an image.

    // The icon view can have a different size from us. For example, it starts
    // out empty if our first child is added after Fabric sized us. UIKit
    // never lays us out on Fabric, since we're not in the view hierarchy, so
    // we copy our size here.
    if (!CGSizeEqualToSize(self.bounds.size, CGSizeZero)) {
        [_iconView setFrame:CGRectMake(0, 0, self.bounds.size.width, self.bounds.size.height)];
    }

    // An empty image shows nothing. Without an icon, Google would show a pin,
    // e.g. while the image prop is still loading.
    _realMarker.icon = CGRectIsEmpty(_iconView.bounds) ? [UIImage new] : AIRGoogleMapDrawViewIntoImage(_iconView);
    _realMarker.iconView = nil;
    _realMarker.tracksViewChanges = NO;
}

- (void)setNeedsRedraw {
    _needsRedraw = YES;
}

/**
 * For adding and removing our direct children. The mounting transaction
 * reports those with our own tag. We can't look for that one, since every
 * change to our props has it too, like a new coordinate.
 */
- (void)setNeedsRedrawIfTracking {
    if (_tracksViewChanges) {
        _needsRedraw = YES;
    }
}

- (void)redrawIfNeededAfterMountingTransaction:(NSSet<NSNumber *> *)changedViewTags {
    // Most transactions change views outside our icon, like other markers or
    // the rest of the screen. Google already tracks the views it renders.
    BOOL haveTrackedViewsChanged = _tracksViewChanges && ![self letsGoogleRenderViews] && [_iconViewTags intersectsSet:changedViewTags];
    if (_needsRedraw || haveTrackedViewsChanged) {
        [self redraw];
    }
}

/**
 * Whether Google renders our views, instead of us drawing them into an image.
 * Google renders them again every frame, so animations that React doesn't
 * know about play.
 */
- (BOOL)letsGoogleRenderViews {
#ifdef RCT_NEW_ARCH_ENABLED
    return _tracksViewAnimations || _animatedImageViews.count > 0;
#else
    // Only Fabric tells us when React changed our views
    return YES;
#endif
}

/**
 * Sets the icon Google shows when we don't have any views. When we do, we
 * leave it alone, since it can be the image we drew of them.
 */
- (void)updateIconWithoutViews {
    if (_iconView) return;
    if (_iconSrc) {
        // While the first image loads, show nothing instead of a pin (cf. https://github.com/react-native-maps/react-native-maps/issues/3657)
        _realMarker.icon = _iconImage ?: [UIImage new];
    } else {
        _realMarker.icon = _pinColor ? [GMSMarker markerImageWithColor:_pinColor] : nil;
    }
}

/** Asks Google to render our views again */
- (void)redrawWithGoogle {
    if (!_realMarker.iconView) return;

    BOOL oldValue = _realMarker.tracksViewChanges;

    if (oldValue == YES)
    {
        // Immediate refresh, like right now. Not waiting for next frame.
        UIView *view = _realMarker.iconView;
        _realMarker.iconView = nil;
        _realMarker.iconView = view;
    }
    else
    {
        // Refresh according to docs
        _realMarker.tracksViewChanges = YES;
        _realMarker.tracksViewChanges = NO;
    }
}

/** Finds the views in our icon, so we can redraw when one of them changes */
- (void)trackIconViews {
    NSMutableSet<NSNumber *> *tags = [NSMutableSet new];
    NSMutableSet<UIImageView *> *imageViews = [NSMutableSet new];
    NSMutableArray<UIView *> *viewsToVisit = [NSMutableArray arrayWithObject:_iconView];
    while (viewsToVisit.count > 0) {
        UIView *view = viewsToVisit.lastObject;
        [viewsToVisit removeLastObject];
        // Fabric sets each view's tag to its React tag. Views from old
        // architecture libraries only have a reactTag.
        NSNumber *tag = view.tag != 0 ? @(view.tag) : view.reactTag;
        if (tag) {
            [tags addObject:tag];
        }
        if ([view isKindOfClass:[UIImageView class]]) {
            [imageViews addObject:(UIImageView *)view];
        }
        [viewsToVisit addObjectsFromArray:view.subviews];
    }
    _iconViewTags = tags;
    [self observeImageViews:imageViews];
}

/**
 * An <Image> sets its picture when it finishes loading, outside of any
 * mounting transaction. We observe image views so that it shows up.
 */
- (void)observeImageViews:(NSSet<UIImageView *> *)imageViews {
    for (UIImageView *imageView in _observedImageViews) {
        if (![imageViews containsObject:imageView]) {
            [imageView removeObserver:self forKeyPath:@"image" context:iconImageObserverContext];
            [_animatedImageViews removeObject:imageView];
        }
    }
    for (UIImageView *imageView in imageViews) {
        if (![_observedImageViews containsObject:imageView]) {
            [imageView addObserver:self forKeyPath:@"image" options:0 context:iconImageObserverContext];
            [self updateIsAnimated:imageView];
        }
    }
    _observedImageViews = [imageViews copy];
}

- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id> *)change
                       context:(void *)context {
    if (context != iconImageObserverContext) {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
        return;
    }
    [self updateIsAnimated:object];
    if (!_tracksViewChanges) return;
    // If this happens during a mounting transaction, we redraw when it ends.
    // Otherwise, we redraw one time for all images that load together.
    _needsRedraw = YES;
    __weak AIRGoogleMapMarker *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        [weakSelf redrawIfNeededAfterMountingTransaction:[NSSet new]];
    });
}

/**
 * Call when an image view gets a new image. React Native's image view doesn't
 * notify us of each frame it plays, and its image is then only that frame, so
 * we have to remember whether it's animated.
 */
- (void)updateIsAnimated:(UIImageView *)imageView {
    if (isAnimatedImage(imageView.image)) {
        [_animatedImageViews addObject:imageView];
    } else {
        [_animatedImageViews removeObject:imageView];
    }
}

- (UIView *)markerInfoContents {
    if (self.calloutView && !self.calloutView.tooltip) {
        return self.calloutView;
    }
    return nil;
}

- (UIView *)markerInfoWindow {
    if (self.calloutView && self.calloutView.tooltip) {
        return self.calloutView;
    }
    return nil;
}

- (void)didTapInfoWindowOfMarker:(AIRGMSMarker *)marker point:(CGPoint)point frame:(CGRect)frame {
    if (self.calloutView && self.calloutView.onPress) {
        //todo: why not 'callout-press' ?
        id event = @{
            @"action": @"marker-overlay-press",
            @"id": self.identifier ?: @"unknown",
            @"point": @{
                @"x": @(point.x),
                @"y": @(point.y),
            },
            @"frame": @{
                @"x": @(frame.origin.x),
                @"y": @(frame.origin.y),
                @"width": @(frame.size.width),
                @"height": @(frame.size.height),
            }
        };
        self.calloutView.onPress(event);
    }
}

- (void)didTapInfoWindowOfMarker:(AIRGMSMarker *)marker {
    [self didTapInfoWindowOfMarker:marker point:CGPointMake(-1, -1) frame:CGRectZero];
}

- (void)didTapInfoWindowOfMarker:(AIRGMSMarker *)marker subview:(AIRGoogleMapCalloutSubview*)subview point:(CGPoint)point frame:(CGRect)frame {
    if (subview && subview.onPress) {
        //todo: why not 'callout-inside-press' ?
        id event = @{
            @"action": @"marker-inside-overlay-press",
            @"id": self.identifier ?: @"unknown",
            @"point": @{
                @"x": @(point.x),
                @"y": @(point.y),
            },
            @"frame": @{
                @"x": @(frame.origin.x),
                @"y": @(frame.origin.y),
                @"width": @(frame.size.width),
                @"height": @(frame.size.height),
            }
        };
        subview.onPress(event);
    } else {
        [self didTapInfoWindowOfMarker:marker point:point frame:frame];
    }
}

- (void)didBeginDraggingMarker:(AIRGMSMarker *)marker {
    if (!self.onDragStart) return;
    self.onDragStart([self makeEventData]);
}

- (void)didEndDraggingMarker:(AIRGMSMarker *)marker {
    if (!self.onDragEnd) return;
    self.onDragEnd([self makeEventData]);
}

- (void)didDragMarker:(AIRGMSMarker *)marker {
    if (!self.onDrag) return;
    self.onDrag([self makeEventData]);
}

- (void)setCoordinate:(CLLocationCoordinate2D)coordinate {
    _realMarker.position = coordinate;
    _coordinates = coordinate;
}

- (CLLocationCoordinate2D)coordinate {
    return _realMarker.position;
}

- (void)setRotation:(CLLocationDegrees)rotation {
    _realMarker.rotation = rotation;
    _rotation = rotation;
}

- (CLLocationDegrees)rotation {
    return _realMarker.rotation;
}

- (void)setIdentifier:(NSString *)identifier {
    _realMarker.identifier = identifier;
    _identifier = identifier;
}

- (NSString *)identifier {
    return _realMarker.identifier;
}

- (void)setOnPress:(RCTBubblingEventBlock)onPress {
    _realMarker.onPress = onPress;
    _onPress = onPress;
}

- (RCTBubblingEventBlock)onPress {
    return _realMarker.onPress;
}

- (void)setOnSelect:(RCTDirectEventBlock)onSelect {
    _realMarker.onSelect = onSelect;
    _onSelect = onSelect;
}

- (RCTDirectEventBlock)onSelect {
    return _realMarker.onSelect;
}

- (void)setOnDeselect:(RCTDirectEventBlock)onDeselect {
    _realMarker.onDeselect = onDeselect;
    _onDeselect = onDeselect;
}

- (RCTDirectEventBlock)onDeselect {
    return _realMarker.onDeselect;
}

// Core Animation animates layer changes over 0.25s by default, including this
// opacity. Animated sets a new one every frame, so the marker would lag
// behind. We turn that off, so each opacity shows immediately:
// https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreAnimation_guide/ReactingtoLayerChanges/ReactingtoLayerChanges.html#//apple_ref/doc/uid/TP40004514-CH7-SW3
- (void)setOpacity:(double)opacity
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _realMarker.opacity = opacity;
    _opacity = opacity;
    [CATransaction commit];
}

- (void)setImageSrc:(NSString *)imageSrc
{
    _imageSrc = imageSrc;

    if (_reloadImageCancellationBlock) {
        _reloadImageCancellationBlock();
        _reloadImageCancellationBlock = nil;
    }

    if (!_imageSrc) {
        if (_iconImageView) [_iconImageView removeFromSuperview];
        [self setNeedsRedrawIfTracking];
        return;
    }

    if (!_iconImageView) {
        // prevent glitch with marker (cf. https://github.com/react-native-maps/react-native-maps/issues/738)
        UIImageView *empyImageView = [[UIImageView alloc] init];
        _iconImageView = empyImageView;
        [self iconViewInsertSubview:_iconImageView atIndex:0];
    }
    __weak AIRGoogleMapMarker* weakSelf = self;

    _reloadImageCancellationBlock = [[[RCTBridge currentBridge] moduleForName:@"ImageLoader"] loadImageWithURLRequest:[RCTConvert NSURLRequest:_imageSrc]
                                                                                               size:self.bounds.size
                                                                                              scale:RCTScreenScale()
                                                                                            clipped:YES
                                                                                         resizeMode:RCTResizeModeCenter
                                                                                      progressBlock:nil
                                                                                   partialLoadBlock:nil
                                                                                    completionBlock:^(NSError *error, UIImage *image) {
        if (error) {
            // TODO(lmr): do something with the error?
            NSLog(@"%@", error);
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            __strong AIRGoogleMapMarker* strongSelf  = weakSelf;

            // TODO(gil): This way allows different image sizes
            if (strongSelf->_iconImageView) [strongSelf->_iconImageView removeFromSuperview];

            // ... but this way is more efficient?
            //                                                                   if (_iconImageView) {
            //                                                                     [_iconImageView setImage:image];
            //                                                                     return;
            //                                                                   }

            UIImageView *imageView = [[UIImageView alloc] initWithImage:image];

            // TODO: w,h or pixel density could be a prop.
            float density = 1;
            float w = image.size.width/density;
            float h = image.size.height/density;
            CGRect bounds = CGRectMake(0, 0, w, h);

            imageView.contentMode = UIViewContentModeScaleAspectFit;
            [imageView setFrame:bounds];

            // NOTE: sizeToFit doesn't work instead. Not sure why.
            // TODO: Doing it this way is not ideal because it causes things to reshuffle
            //       when the image loads IF the image is larger than the UIView.
            //       Shouldn't required images have size info automatically via RN?
            CGRect selfBounds = unionRect(bounds, self.bounds);
            [strongSelf setFrame:selfBounds];

            strongSelf->_iconImageView = imageView;
            [strongSelf iconViewInsertSubview:imageView atIndex:0];
            [strongSelf layoutSubviews];
            [strongSelf redraw];
        });
    }];
}

- (void)setIconSrc:(NSString *)iconSrc
{
    _iconSrc = iconSrc;

    if (_reloadImageCancellationBlock) {
        _reloadImageCancellationBlock();
        _reloadImageCancellationBlock = nil;
    }

    if (!_iconSrc) {
        _iconImage = nil;
        [self updateIconWithoutViews];
        return;
    }
    [self updateIconWithoutViews];

    _reloadImageCancellationBlock =
    [[[RCTBridge currentBridge] moduleForName:@"ImageLoader"] loadImageWithURLRequest:[RCTConvert NSURLRequest:_iconSrc]
                                                               size:self.bounds.size
                                                              scale:RCTScreenScale()
                                                            clipped:YES
                                                         resizeMode:RCTResizeModeCenter
                                                      progressBlock:nil
                                                   partialLoadBlock:nil
                                                    completionBlock:^(NSError *error, UIImage *image) {
        if (error) {
            // TODO(lmr): do something with the error?
            NSLog(@"%@", error);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_iconImage = image;
            [self updateIconWithoutViews];
        });
    }];
}

- (void)setTitle:(NSString *)title {
    _realMarker.title = [title copy];
    _title = title;
}

- (NSString *)title {
    return _realMarker.title;
}

- (void)setSubtitle:(NSString *)subtitle {
    _realMarker.snippet = subtitle;
    _subtitle = subtitle;
}

- (NSString *)subtitle {
    return _realMarker.snippet;
}

- (void)setPinColor:(UIColor *)pinColor {
    _pinColor = pinColor;
    [self updateIconWithoutViews];
}

- (void)setAnchor:(CGPoint)anchor {
    _anchor = anchor;
    _realMarker.groundAnchor = anchor;
}

- (void)setCalloutAnchor:(CGPoint)calloutAnchor {
    _calloutAnchor = calloutAnchor;
    _realMarker.infoWindowAnchor = calloutAnchor;
}


- (void)setZIndex:(NSInteger)zIndex
{
    _zIndex = zIndex;
    _realMarker.zIndex = (int)zIndex;
}

- (void)setDraggable:(BOOL)draggable {
    _realMarker.draggable = draggable;
    _draggable = draggable;
}

- (BOOL)draggable {
    return _realMarker.draggable;
}

- (void)setTappable:(BOOL)tappable {
    _realMarker.tappable = tappable;
    _tappable = tappable;
}

- (BOOL)tappable {
    return _realMarker.tappable;
}

- (void)setFlat:(BOOL)flat {
    _realMarker.flat = flat;
    _flat = flat;
}

- (BOOL)flat {
    return _realMarker.flat;
}

- (void)setTracksViewChanges:(BOOL)tracksViewChanges {
    // Draw when tracking turns on, to catch up with changes we ignored. Also
    // draw one last time when it turns off. A common pattern is
    // tracksViewChanges={!imageLoaded}: the same React update that turns
    // tracking off can also change our views.
    if (_tracksViewChanges != tracksViewChanges) {
        _needsRedraw = YES;
    }
    _tracksViewChanges = tracksViewChanges;
    _realMarker.tracksViewChanges = [self letsGoogleRenderViews] && tracksViewChanges;
}

- (BOOL)tracksViewChanges {
    return _tracksViewChanges;
}

- (void)setTracksViewAnimations:(BOOL)tracksViewAnimations {
    _tracksViewAnimations = tracksViewAnimations;
    // Switch between Google rendering our views and us drawing them
    _needsRedraw = YES;
}

- (BOOL)tracksViewAnimations {
    return _tracksViewAnimations;
}

- (void)setTracksInfoWindowChanges:(BOOL)tracksInfoWindowChanges {
    _tracksInfoWindowChanges = tracksInfoWindowChanges;
    _realMarker.tracksInfoWindowChanges = tracksInfoWindowChanges;
}

- (BOOL)tracksInfoWindowChanges {
    return _realMarker.tracksInfoWindowChanges;
}


- (id)makeEventData:(NSString *)action {
    CLLocationCoordinate2D coordinate = self.realMarker.position;
    CGPoint position = [self.realMarker.map.projection pointForCoordinate:coordinate];

    return @{
        @"id": self.identifier ?: @"unknown",
        @"position": @{
            @"x": @(position.x),
            @"y": @(position.y),
        },
        @"coordinate": @{
            @"latitude": @(coordinate.latitude),
            @"longitude": @(coordinate.longitude),
        },
        @"action": action,
    };
}

- (id)makeEventData {
    return [self makeEventData:@"unknown"];
}

@end

#endif
