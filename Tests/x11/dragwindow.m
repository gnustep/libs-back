/* The window that carries a drag image follows the pointer, so it must be
 * override-redirect before it is mapped: a window manager would otherwise
 * frame and place it.  With an alpha channel it is also cleared to
 * transparent black, so that its first frame is not a copy of the screen
 * beneath it.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

#include <X11/Xlib.h>
#include <X11/Xutil.h>

static unsigned long
clearedPixel(Display *dpy, Window xwin)
{
  GC gc = XCreateGC(dpy, xwin, 0, NULL);
  XImage *image;
  unsigned long pixel;

  XSetForeground(dpy, gc, 0xffff0000);
  XFillRectangle(dpy, xwin, gc, 0, 0, 8, 8);
  XFreeGC(dpy, gc);
  XClearWindow(dpy, xwin);
  XSync(dpy, False);
  image = XGetImage(dpy, xwin, 4, 4, 1, 1, AllPlanes, ZPixmap);
  pixel = XGetPixel(image, 0, 0);
  XDestroyImage(image);
  return pixel;
}

int
main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  GSDisplayServer *srv;
  NSWindow *w;
  XWindowAttributes attrs;
  Display *dpy;
  Window xwin;

  START_SET("drag image window")

  NS_DURING
    [NSApplication sharedApplication];
  NS_HANDLER
    SKIP("no display or backend")
  NS_ENDHANDLER

  srv = GSCurrentServer();
  if (![srv isKindOfClass: NSClassFromString(@"XGServer")])
    {
      SKIP("needs the X11 backend")
    }
  dpy = (Display *)[srv serverDevice];
  w = [(NSView *)[srv dragInfo] window];
  [w setFrame: NSMakeRect(10, 10, 32, 32) display: NO];
  [w orderFront: nil];
  xwin = (Window)[w windowRef];
  XGetWindowAttributes(dpy, xwin, &attrs);

  PASS(attrs.override_redirect, "the drag image window is override-redirect");
  PASS(attrs.save_under, "the drag image window saves what is under it");

  if (attrs.depth != 32)
    {
      SKIP("the screen has no visual with an alpha channel")
    }
  PASS(clearedPixel(dpy, xwin) == 0,
       "the drag image window is cleared to transparent black");

  [w orderOut: nil];

  END_SET("drag image window")

  [pool release];
  return 0;
}

#else

int
main(void)
{
  START_SET("drag image window")
  SKIP("the x11 backend is not being built")
  END_SET("drag image window")
  return 0;
}

#endif
