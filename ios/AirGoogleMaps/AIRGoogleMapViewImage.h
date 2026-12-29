//
//  AIRGoogleMapViewImage.h
//  AirMaps
//

#ifdef HAVE_GOOGLE_MAPS

#import <UIKit/UIKit.h>

/**
 * Draws a view that isn't on screen, and everything in it, into an image.
 * The view must already have its size.
 */
UIImage *AIRGoogleMapDrawViewIntoImage(UIView *view);

#endif
