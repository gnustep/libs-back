/* A window created while no window manager is running has no decoration, so
 * its frame is its content.  When a window manager starts and decorates it,
 * the frame the application sees has to grow by the decoration: otherwise the
 * application keeps a frame that is too small, and the next time it sets the
 * frame the content is cut by the height of the title bar.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>
#include "FakeWindowManager.h"

int
main(int argc, const char **argv)
{
  START_SET("frame after a late window manager")

  pid_t		wm;
  NSWindow	*window;
  NSDate	*end;
  CGFloat	before;
  CGFloat	after;

  if (getenv("DISPLAY") == NULL || *getenv("DISPLAY") == '\0')
    {
      SKIP("no window server available")
    }

  (void)fakeWMStart;
  wm = fork();
  if (wm < 0)
    {
      SKIP("the test window manager did not start")
    }
  if (wm == 0)
    {
      usleep(2000000);
      fakeWMRun(FakeWMReparenting);
    }

  [[NSUserDefaults standardUserDefaults]
    setBool: YES forKey: @"GSBackHandlesWindowDecorations"];
  [[NSUserDefaults standardUserDefaults]
    setBool: YES forKey: @"GSIgnoreRootOffsets"];

  [NSApplication sharedApplication];
  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 300, 200)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  before = [window frame].size.height;
  [[NSRunLoop currentRunLoop] runUntilDate:
    [NSDate dateWithTimeIntervalSinceNow: 3.0]];
  [window orderFront: nil];

  end = [NSDate dateWithTimeIntervalSinceNow: 6.0];
  while ([end timeIntervalSinceNow] > 0
    && [window frame].size.height == before)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
        beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
    }
  after = [window frame].size.height;

  kill(wm, SIGKILL);

  PASS(after == before + FAKE_WM_TOP,
    "the frame grows by the title bar when a window manager decorates the window");

  END_SET("frame after a late window manager")

  return 0;
}

#else

int
main(int argc, const char **argv)
{
  START_SET("frame after a late window manager")
    SKIP("back is not built with the x11 server")
  END_SET("frame after a late window manager")
  return 0;
}

#endif
