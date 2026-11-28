/* A window created with a style that is not resizable has its minimum and
 * maximum size published equal to its size, which some window managers need
 * before they stop offering resizing.  When the window is then given its
 * real, resizable style, the published hints have to be freed again, or a
 * window manager keeps treating the window as one of fixed size.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xutil.h>
#include "FakeWindowManager.h"

static BOOL
fixedSize(Display *dpy, Window w)
{
  XSizeHints	hints;
  long		supplied;

  memset(&hints, 0, sizeof(hints));
  XSync(dpy, False);
  if (XGetWMNormalHints(dpy, w, &hints, &supplied) == 0)
    {
      return NO;
    }
  return ((hints.flags & PMinSize) && (hints.flags & PMaxSize)
    && hints.min_width == hints.max_width
    && hints.min_height == hints.max_height) ? YES : NO;
}

int
main(int argc, const char **argv)
{
  START_SET("style hints")

  extern void	initialize_gnustep_backend(void);
  GSDisplayServer *srv = nil;
  Display	*dpy;
  pid_t		wm;
  int		win;
  Window	ident;
  unsigned	fixed = NSTitledWindowMask | NSClosableWindowMask;

  if (getenv("DISPLAY") == NULL || *getenv("DISPLAY") == '\0')
    {
      SKIP("no window server available")
    }

  wm = fakeWMStart(FakeWMDecorating);
  if (wm < 0)
    {
      SKIP("the test window manager did not start")
    }

  [[NSUserDefaults standardUserDefaults]
    setBool: YES forKey: @"GSIgnoreRootOffsets"];

  NS_DURING
    {
      initialize_gnustep_backend();
      srv = [GSDisplayServer serverWithAttributes: nil];
    }
  NS_HANDLER
    {
      NSLog(@"the display server did not start: %@", localException);
      kill(wm, SIGKILL);
      SKIP("It looks like the GNUstep backend is not installed")
    }
  NS_ENDHANDLER

  if (srv == nil || [srv isMemberOfClass: [GSDisplayServer class]])
    {
      kill(wm, SIGKILL);
      SKIP("no concrete display server")
    }
  [GSDisplayServer setCurrentServer: srv];

  dpy = XOpenDisplay(NULL);
  win = [srv window: NSMakeRect(100, 100, 200, 150)
		   : NSBackingStoreNonretained
		   : fixed];
  ident = (Window)(uintptr_t)[srv windowDevice: win];
  [srv placewindow: NSMakeRect(120, 120, 200, 150) : win];

  [srv flushwindowrect: NSMakeRect(0, 0, 1, 1) : win];
  PASS(fixedSize(dpy, ident),
    "a window of a style that is not resizable is published as fixed size");

  [srv stylewindow: fixed | NSResizableWindowMask : win];
  [srv flushwindowrect: NSMakeRect(0, 0, 1, 1) : win];
  PASS(fixedSize(dpy, ident) == NO,
    "a window given a resizable style is no longer published as fixed size");

  XCloseDisplay(dpy);
  kill(wm, SIGKILL);

  END_SET("style hints")

  return 0;
}

#else

int
main(int argc, const char **argv)
{
  START_SET("style hints")
    SKIP("back is not built with the x11 server")
  END_SET("style hints")
  return 0;
}

#endif
