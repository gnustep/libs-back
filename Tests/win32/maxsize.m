/* A window's maximize box and its maximum size (-setmaxsize::).
 *
 * -setmaxsize:: toggled WS_MAXIMIZEBOX (XOR) whenever a maximum size was
 * set, so setting one twice gave the box back, and it added the box for
 * any unlimited size, so every window that can't be resized got one: the
 * gui sets the maximum size (10000x10000, unlimited) as each window is
 * created.  A maximum size now takes the box away, and an unlimited one
 * gives it back only to a resizable window with a caption, as
 * -windowStyleForGSStyle: gives it.
 *
 * The test reads the window's style from Windows after each change:
 * - a resizable titled window has the box; a maximum size takes it away,
 *   another maximum size leaves it away, and an unlimited size brings it
 *   back;
 * - a titled window that can't be resized has no box, before and after an
 *   unlimited maximum size.
 * This guards against the toggle and against a box on a window that can't
 * be resized, and also against losing the box a resizable window should
 * have.  It skips when no window can be created.
 *
 * win32 backend only: it skips on every other backend.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_win32) \
  && BUILD_SERVER == SERVER_win32

#import <AppKit/AppKit.h>
#define WIN32_LEAN_AND_MEAN 1
#include <windows.h>

static BOOL
HasMaximizeBox(NSWindow *window)
{
  HWND hwnd = (HWND)(intptr_t)[window windowNumber];

  return (GetWindowLongPtr(hwnd, GWL_STYLE) & WS_MAXIMIZEBOX) ? YES : NO;
}

int
main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSWindow *resizable = nil;
  NSWindow *fixed = nil;

  START_SET("maximize box and maximum size")

  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      SKIP("no display available")
    }
  NS_ENDHANDLER

  resizable = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 300, 200)
              styleMask: (NSTitledWindowMask | NSClosableWindowMask
                          | NSMiniaturizableWindowMask | NSResizableWindowMask)
                backing: NSBackingStoreBuffered
                  defer: NO];
  fixed = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(450, 100, 300, 200)
              styleMask: (NSTitledWindowMask | NSClosableWindowMask)
                backing: NSBackingStoreBuffered
                  defer: NO];
  if ([resizable windowNumber] <= 0 || [fixed windowNumber] <= 0)
    {
      SKIP("no window could be created")
    }
  [resizable setReleasedWhenClosed: NO];
  [fixed setReleasedWhenClosed: NO];
  [resizable orderFront: nil];
  [fixed orderFront: nil];

  PASS(HasMaximizeBox(resizable),
       "a resizable titled window has a maximize box");
  [resizable setMaxSize: NSMakeSize(400, 300)];
  PASS(HasMaximizeBox(resizable) == NO,
       "a maximum size takes the maximize box away");
  [resizable setMaxSize: NSMakeSize(500, 300)];
  PASS(HasMaximizeBox(resizable) == NO,
       "a second maximum size leaves the maximize box away");
  [resizable setMaxSize: NSMakeSize(10000, 10000)];
  PASS(HasMaximizeBox(resizable),
       "an unlimited maximum size gives the maximize box back");

  PASS(HasMaximizeBox(fixed) == NO,
       "a titled window that can't be resized has no maximize box");
  [fixed setMaxSize: NSMakeSize(10000, 10000)];
  PASS(HasMaximizeBox(fixed) == NO,
       "an unlimited maximum size gives it none");

  [resizable close];
  [fixed close];
  RELEASE(resizable);
  RELEASE(fixed);

  END_SET("maximize box and maximum size")

  DESTROY(arp);
  return 0;
}

#else

int
main(int argc, char **argv)
{
  START_SET("maximize box and maximum size")
  SKIP("win32 backend only")
  END_SET("maximize box and maximum size")
  return 0;
}

#endif
