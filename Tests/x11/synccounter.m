/* Window teardown must release the independent EWMH resize sync counter.
 * Repeated offscreen image-cache windows used to leak one counter each. */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) \
  && BUILD_SERVER == SERVER_x11 && defined(HAVE_X11_EXTENSIONS_SYNC_H)
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/extensions/sync.h>

static int lastError;
static int recordError(Display *display, XErrorEvent *event)
{
  lastError = event->error_code;
  return 0;
}

static XSyncCounter counterForWindow(GSDisplayServer *server, int tag)
{
  Display *display = [server serverDevice];
  Window window = (Window)[server windowDevice:tag];
  Atom type;
  int format;
  unsigned long count, remaining;
  unsigned char *data = NULL;
  XSyncCounter counter = None;

  XGetWindowProperty(display, window,
    XInternAtom(display, "_NET_WM_SYNC_REQUEST_COUNTER", False),
    0, 1, False, XA_CARDINAL, &type, &format, &count, &remaining, &data);
  if (type == XA_CARDINAL && format == 32 && count == 1)
    counter = *(unsigned long *)data;
  if (data) XFree(data);
  return counter;
}

int main(int argc, const char **argv)
{
  START_SET("window sync counter lifetime")
  extern BOOL initialize_gnustep_backend(void);
  if (!getenv("DISPLAY") || !*getenv("DISPLAY"))
    { SKIP("no X11 display available") }

  /* An explicit bundle permits testing an uninstalled backend build. */
  if (argc > 1)
    {
      NSBundle *bundle = [NSBundle bundleWithPath:
        [NSString stringWithUTF8String:argv[1]]];
      if (![bundle load])
        [NSException raise:NSInternalInconsistencyException
                    format:@"Cannot load test backend %@", bundle];
      [NSClassFromString(@"GSBackend") performSelector:@selector(initializeBackend)];
    }
  else
    initialize_gnustep_backend();

  GSDisplayServer *server = [GSDisplayServer serverWithAttributes:nil];
  [GSDisplayServer setCurrentServer:server];
  Display *display = [server serverDevice];
  int eventBase, errorBase;
  if (!XSyncQueryExtension(display, &eventBase, &errorBase))
    { SKIP("X11 server has no SYNC extension") }

  int survivor = [server window:NSMakeRect(0, 0, 64, 64)
    :NSBackingStoreRetained :NSBorderlessWindowMask];
  XSyncCounter liveCounter = counterForWindow(server, survivor);
  BOOL created = YES, released = YES, preserved = YES;
  XSyncValue value;
  unsigned int i;
  for (i = 0; i < 128; i++)
    {
      NSAutoreleasePool *iteration = [NSAutoreleasePool new];
      int tag = [server window:NSMakeRect(0, 0, 64, 64)
        :NSBackingStoreRetained :NSBorderlessWindowMask];
      XSyncCounter counter = counterForWindow(server, tag);
      created = (counter != None && XSyncQueryCounter(display, counter, &value))
        && created;
      [server termwindow:tag];
      XSync(display, False);
      int (*oldHandler)(Display *, XErrorEvent *) = XSetErrorHandler(recordError);
      lastError = 0;
      Bool exists = XSyncQueryCounter(display, counter, &value);
      XSync(display, False);
      released = (!exists && lastError == errorBase + XSyncBadCounter) && released;
      XSetErrorHandler(oldHandler);
      preserved = XSyncQueryCounter(display, liveCounter, &value) && preserved;
      [iteration drain];
    }
  PASS(created, "every new window publishes a usable sync counter");
  PASS(released, "128 window teardowns leave no live sync counters behind");
  PASS(preserved, "teardown preserves the counter of another live window");
  [server termwindow:survivor];
  END_SET("window sync counter lifetime")
  return 0;
}
#else
int main(void)
{
  START_SET("window sync counter lifetime")
  SKIP("backend is not built with X11 SYNC support")
  END_SET("window sync counter lifetime")
  return 0;
}
#endif
