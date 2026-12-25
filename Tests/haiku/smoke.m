/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#import <AppKit/AppKit.h>

@interface SmokeDelegate : NSObject
{
  NSWindow *window;
  NSTextField *status;
  NSUInteger clicks;
}
@end
@implementation SmokeDelegate
- (void) applicationDidFinishLaunching: (NSNotification *)notification
{
  NSLog(@"HaikuSmoke: creating test window");
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(120, 120, 480, 240)
    styleMask: NSTitledWindowMask | NSClosableWindowMask | NSMiniaturizableWindowMask
      | NSResizableWindowMask backing: NSBackingStoreBuffered defer: NO];
  [window setTitle: @"GNUstep on Haiku"];
  [window setReleasedWhenClosed: NO];
  [window setDelegate: self];
  [window setMinSize: NSMakeSize(360, 180)];
  NSTextField *input = [[NSTextField alloc] initWithFrame: NSMakeRect(20, 155, 440, 30)];
  [input setStringValue: @"Edit me: arrows, Shift, accented text"];
  [input setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [[window contentView] addSubview: input];
  [input release];
  NSButton *button = [[NSButton alloc] initWithFrame: NSMakeRect(20, 95, 150, 32)];
  [button setTitle: @"Click me"];
  [button setTarget: self];
  [button setAction: @selector(clicked:)];
  [[window contentView] addSubview: button];
  [button release];
  NSButton *resize = [[NSButton alloc] initWithFrame: NSMakeRect(190, 95, 150, 32)];
  [resize setTitle: @"Resize window"];
  [resize setTarget: self];
  [resize setAction: @selector(resize:)];
  [[window contentView] addSubview: resize];
  [resize release];
  status = [[NSTextField alloc] initWithFrame: NSMakeRect(20, 35, 440, 40)];
  [status setEditable: NO];
  [status setBordered: NO];
  [status setDrawsBackground: NO];
  [status setStringValue: @"Drag and resize this window. First close is rejected."];
  [status setAutoresizingMask: NSViewWidthSizable];
  [[window contentView] addSubview: status];
  [window makeKeyAndOrderFront: nil];
  [window makeFirstResponder: input];
  NSLog(@"HaikuSmoke: window ready %@", NSStringFromRect([window frame]));
}
- (void) clicked: (id)sender
{
  [status setStringValue: [NSString stringWithFormat: @"Button clicked %lu times", (unsigned long)++clicks]];
  NSLog(@"HaikuSmoke: button clicked %lu times", (unsigned long)clicks);
}
- (void) resize: (id)sender
{
  NSRect frame = [window frame];
  CGFloat delta = frame.size.width < 600 ? 120 : -120;
  frame.origin.y -= delta;
  frame.size.width += delta;
  frame.size.height += delta;
  [window setFrame: frame display: YES];
}
- (void) windowDidResize: (NSNotification *)notification
{
  NSLog(@"HaikuSmoke: resized %@", NSStringFromRect([window frame]));
}
- (BOOL) windowShouldClose: (id)sender
{
  static BOOL rejected = NO;
  if (!rejected)
    {
      rejected = YES;
      [status setStringValue: @"Close rejected successfully. Close again to quit."];
      NSLog(@"HaikuSmoke: first close rejected");
      return NO;
    }
  return YES;
}
- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)application
{ return YES; }
- (void) dealloc
{
  [status release];
  [window release];
  [super dealloc];
}
@end
int main(int argc, char **argv, char **env)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSProcessInfo initializeWithArguments: argv count: argc environment: env];
  NSLog(@"HaikuSmoke: initializing application");
  [NSApplication sharedApplication];
  NSLog(@"HaikuSmoke: application initialized");
  SmokeDelegate *delegate = [SmokeDelegate new];
  [NSApp setDelegate: delegate];
  [NSApp run];
  [NSApp setDelegate: nil];
  [delegate release];
  [pool drain];
  return 0;
}
