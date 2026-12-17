/* Regression check for stale native focus callbacks. Requires Haiku app_server.
 * SPDX-License-Identifier: LGPL-2.1-or-later */
#import <AppKit/AppKit.h>
#include <stdlib.h>

@interface FocusProbe : NSObject
{
  NSWindow *first, *second;
  int changes;
}
@end

@implementation FocusProbe
- (void) applicationDidFinishLaunching: (NSNotification *)notification
{
  first = [[NSWindow alloc] initWithContentRect: NSMakeRect(200, 200, 300, 200)
    styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
    backing: NSBackingStoreBuffered defer: NO];
  second = [[NSWindow alloc] initWithContentRect: NSMakeRect(240, 240, 300, 200)
    styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
    backing: NSBackingStoreBuffered defer: NO];
  [first setTitle: @"Focus regression A"];
  [second setTitle: @"Focus regression B"];
  [[NSNotificationCenter defaultCenter] addObserver: self selector: @selector(key:)
    name: NSWindowDidBecomeKeyNotification object: nil];
  for (int i = 0; i < 20; i++)
    {
      [first makeKeyAndOrderFront: nil];
      [second makeKeyAndOrderFront: nil];
    }
  [NSTimer scheduledTimerWithTimeInterval: 3 target: self selector: @selector(done:)
    userInfo: nil repeats: NO];
}
- (void) key: (NSNotification *)notification
{
  if ([notification object] == first || [notification object] == second)
    changes++;
}
- (void) done: (id)sender
{
  /* All 40 changes happened synchronously on the application thread.
   * Old native callbacks must not manufacture additional key transitions. */
  NSLog(@"%@: 40 requested key transitions, %d observed",
    changes == 40 ? @"PASS" : @"FAIL", changes);
  exit(changes == 40 ? 0 : 1);
}
@end

int main(int argc, char **argv, char **env)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSProcessInfo initializeWithArguments: argv count: argc environment: env];
  [NSApplication sharedApplication];
  FocusProbe *delegate = [FocusProbe new];
  [NSApp setDelegate: delegate];
  [NSApp run];
  [pool drain];
  return 1; /* The timer must complete the check. */
}
