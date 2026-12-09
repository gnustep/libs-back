/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 * Programmatic geometry must not be rolled back by queued native callbacks.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_haiku) \
  && BUILD_SERVER == SERVER_haiku
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

int main(void)
{
  START_SET("Haiku queued window geometry")
  [NSApplication sharedApplication];
  NSWindow *window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(60, 80, 300, 180)
    styleMask: NSTitledWindowMask | NSResizableWindowMask
    backing: NSBackingStoreBuffered defer: NO];
  [window setReleasedWhenClosed: NO];
  [window orderFrontRegardless];
  NSRect requested = NSZeroRect;
  for (unsigned i = 0; i < 20; ++i)
    {
      requested = NSMakeRect(60 + i * 3, 80 + i * 2, 300 + i * 4, 180 + i * 3);
      [window setFrame: requested display: YES];
    }
  [[NSRunLoop currentRunLoop]
    runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.5]];
  PASS_EQUAL(NSStringFromRect([window frame]), NSStringFromRect(requested),
    "queued callbacks preserve the last requested AppKit frame")
  PASS_EQUAL(NSStringFromRect([GSCurrentServer() windowbounds: [window windowNumber]]),
    NSStringFromRect(requested),
    "server bounds preserve the last requested frame")
  [window close];
  [window release];
  END_SET("Haiku queued window geometry")
  return 0;
}
#else
int main(void)
{
  START_SET("Haiku queued window geometry")
  SKIP("requires the Haiku backend")
  END_SET("Haiku queued window geometry")
  return 0;
}
#endif
