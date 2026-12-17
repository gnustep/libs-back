/* -restrictWindow:toImage: cuts a window to the image's outline with a
 * shape mask, which keeps or drops each pixel, so the image's soft edges
 * come out jagged.  When the window has an alpha channel and a compositing
 * manager blends it (one owns _NET_WM_CM_S0), a window that is not opaque
 * shows the image's outline smoothly with its own alpha, and no shape mask
 * must be set.  Without a compositing manager the alpha is ignored and the
 * mask stays, and so it does for an opaque window, which may fill its whole
 * rectangle.
 *
 * The test plays the compositing manager itself by taking the selection.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11 \
  && defined(HAVE_XSHAPE)

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

#include <X11/Xlib.h>
#include <X11/extensions/shape.h>

static void
setCompositorRunning(Display *dpy, BOOL running)
{
  static Window owner = None;

  if (owner == None)
    {
      owner = XCreateSimpleWindow(dpy, DefaultRootWindow(dpy),
                                  0, 0, 1, 1, 0, 0, 0);
    }
  XSetSelectionOwner(dpy, XInternAtom(dpy, "_NET_WM_CM_S0", False),
                     running ? owner : None, CurrentTime);
  XSync(dpy, False);
}

/* YES when the window's bounding shape is anything but its full rectangle. */
static BOOL
isShaped(Display *dpy, Window xwin)
{
  Window root;
  int x, y;
  unsigned width, height, border, depth;
  int count = 0;
  int ordering;
  XRectangle *rects;
  BOOL shaped;

  /* In pixels, which differ from the window's size in points at a scale
     factor other than 1. */
  XGetGeometry(dpy, xwin, &root, &x, &y, &width, &height, &border, &depth);
  rects = XShapeGetRectangles(dpy, xwin, ShapeBounding, &count, &ordering);
  shaped = !(count == 1 && rects[0].x == 0 && rects[0].y == 0
             && rects[0].width == width && rects[0].height == height);
  if (rects != NULL)
    {
      XFree(rects);
    }
  return shaped;
}

/* A disc on a transparent square: soft edges all around. */
static NSImage *
discImage(void)
{
  NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
    initWithBitmapDataPlanes: NULL pixelsWide: 32 pixelsHigh: 32
               bitsPerSample: 8 samplesPerPixel: 4 hasAlpha: YES
                    isPlanar: NO colorSpaceName: NSDeviceRGBColorSpace
                 bytesPerRow: 0 bitsPerPixel: 0];
  NSImage *image = [[NSImage alloc] initWithSize: NSMakeSize(32, 32)];
  int x, y;

  for (y = 0; y < 32; y++)
    {
      for (x = 0; x < 32; x++)
        {
          double d = hypot(x - 15.5, y - 15.5);
          double a = d < 12 ? 1.0 : (d < 14 ? (14 - d) / 2 : 0.0);

          [rep setColor: [NSColor colorWithDeviceRed: 0 green: 0 blue: a
                                                alpha: a]
                    atX: x y: y];
        }
    }
  [image addRepresentation: rep];
  [image setBackgroundColor: [NSColor clearColor]];
  [rep release];
  return [image autorelease];
}

int
main(int argc, const char **argv)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  GSDisplayServer *srv;
  NSWindow *w;
  NSImage *image;
  Display *dpy;
  Window xwin;

  START_SET("restrictWindow shape")

  NS_DURING
    [NSApplication sharedApplication];
  NS_HANDLER
    SKIP("no display or backend")
  NS_ENDHANDLER

  srv = GSCurrentServer();
  /* Only the X11 server has an X display; the others raise on
   * -serverDevice. */
  if (![srv isKindOfClass: NSClassFromString(@"XGServer")])
    {
      SKIP("needs the X11 backend")
    }
  dpy = (Display *)[srv serverDevice];

  image = discImage();
  w = [[NSWindow alloc] initWithContentRect: NSMakeRect(10, 10, 32, 32)
                                  styleMask: NSBorderlessWindowMask
                                    backing: NSBackingStoreNonretained
                                      defer: NO];
  [w setReleasedWhenClosed: NO];
  [w setOpaque: NO];
  xwin = (Window)[w windowRef];
  if ([srv windowdepth: [w windowNumber]] != 32)
    {
      SKIP("the screen has no visual with an alpha channel")
    }

  setCompositorRunning(dpy, NO);
  [srv restrictWindow: [w windowNumber] toImage: image];
  PASS(isShaped(dpy, xwin),
       "without a compositing manager the window is cut to the image");

  setCompositorRunning(dpy, YES);
  [srv restrictWindow: [w windowNumber] toImage: image];
  PASS(!isShaped(dpy, xwin),
       "with a compositing manager the window keeps its full rectangle");

  [w setOpaque: YES];
  [srv restrictWindow: [w windowNumber] toImage: image];
  PASS(isShaped(dpy, xwin),
       "an opaque window is cut to the image also with a compositing manager");
  [w setOpaque: NO];

  setCompositorRunning(dpy, NO);
  [srv restrictWindow: [w windowNumber] toImage: image];
  PASS(isShaped(dpy, xwin),
       "when the compositing manager is gone the shape comes back");

  [w close];
  [w release];

  END_SET("restrictWindow shape")

  [pool release];
  return 0;
}

#else

int
main(int argc, const char **argv)
{
  START_SET("restrictWindow shape")
    SKIP("back is not built with the x11 server and SHAPE")
  END_SET("restrictWindow shape")
  return 0;
}

#endif
