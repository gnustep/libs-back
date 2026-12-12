/* Retained windows restore exposed pixels without waiting for their client. */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>

int
main(void)
{
  START_SET("server backing store")

  NSWindow *window;
  Display *display;
  Window native, cover, child;
  int rootX, rootY;
  XWindowAttributes attributes;
  XImage *image;
  unsigned long expected;
  NSBackingStoreType types[] = { NSBackingStoreBuffered,
                                NSBackingStoreRetained };
  unsigned int i;

  if (getenv("DISPLAY") == NULL)
    {
      SKIP("no window server available")
    }
  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      SKIP("no GNUstep GUI backend installed")
    }
  NS_ENDHANDLER

  display = (Display *)[GSCurrentServer() serverDevice];
  if (DoesBackingStore(DefaultScreenOfDisplay(display)) == NotUseful)
    {
      SKIP("the X server does not support backing store")
    }
  for (i = 0; i < sizeof(types) / sizeof(types[0]); i++)
    {
      window = [[NSWindow alloc]
        initWithContentRect:NSMakeRect(100, 100, 80, 80)
        styleMask:NSBorderlessWindowMask backing:types[i] defer:NO];
      [window setReleasedWhenClosed:NO];
      [window setBackgroundColor:[NSColor redColor]];
      [window orderFront:nil];
      [window display];
      XSync(display, False);
      native = (Window)[window windowRef];
      XGetWindowAttributes(display, native, &attributes);
      image = XGetImage(display, native, 10, 10, 1, 1, AllPlanes, ZPixmap);
      expected = XGetPixel(image, 0, 0);
      XDestroyImage(image);
      XSetWindowBackgroundPixmap(display, native, None);
      XTranslateCoordinates(display, native, DefaultRootWindow(display),
                            0, 0, &rootX, &rootY, &child);
      cover = XCreateSimpleWindow(display, DefaultRootWindow(display),
                                  rootX, rootY, 40, 40, 0, 0,
                                  BlackPixel(display, DefaultScreen(display)));
      XMapWindow(display, cover);
      XSync(display, False);
      XMoveWindow(display, cover, rootX + 40, rootY + 40);
      XSync(display, False);
      /* No AppKit event processing: the server must restore the pixels. */
      image = XGetImage(display, native, 10, 10, 1, 1, AllPlanes, ZPixmap);
      PASS(XGetPixel(image, 0, 0) == expected,
           "moving an overlay immediately restores retained window pixels");
      XDestroyImage(image);
      XDestroyWindow(display, cover);
      [GSCurrentServer() windowbacking:NSBackingStoreNonretained
                                    :[window windowNumber]];
      XGetWindowAttributes(display, native, &attributes);
      PASS(attributes.backing_store == NotUseful,
           "nonretained windows release server backing store");
      [GSCurrentServer() windowbacking:types[i] :[window windowNumber]];
      XGetWindowAttributes(display, native, &attributes);
      PASS(attributes.backing_store == WhenMapped,
           "switching back to retained drawing restores server backing");
      [window close];
      RELEASE(window);
    }

  END_SET("server backing store")
  return 0;
}

#else

int
main(void)
{
  START_SET("server backing store")
  SKIP("not an X11 backend")
  END_SET("server backing store")
  return 0;
}

#endif
