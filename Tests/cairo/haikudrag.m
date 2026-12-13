/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_haiku) \
  && BUILD_SERVER == SERVER_haiku
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

@interface HaikuDropTarget : NSView
{
  BOOL dropped;
}
- (BOOL) dropped;
@end

@implementation HaikuDropTarget
- (NSDragOperation) draggingSourceOperationMaskForLocal: (BOOL)local
{
  return NSDragOperationCopy;
}

- (NSDragOperation) draggingEntered: (id<NSDraggingInfo>)sender
{
  return NSDragOperationCopy;
}

- (BOOL) prepareForDragOperation: (id<NSDraggingInfo>)sender
{
  return YES;
}

- (BOOL) performDragOperation: (id<NSDraggingInfo>)sender
{
  dropped = [[[sender draggingPasteboard] stringForType: NSStringPboardType]
    isEqualToString: @"Haiku palette drop"];
  return dropped;
}

- (BOOL) dropped
{
  return dropped;
}
@end

static NSWindow *testWindow(void)
{
  NSWindow *window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(180, 180, 160, 120)
    styleMask: NSBorderlessWindowMask backing: NSBackingStoreBuffered defer: NO];
  [window setReleasedWhenClosed: NO];
  [window orderFrontRegardless];
  return window;
}

int main(void)
{
  START_SET("Haiku drag destination lookup")
  [NSApplication sharedApplication];
  GSDisplayServer *server = GSCurrentServer();
  NSWindow *back = testWindow();
  NSWindow *front = testWindow();
  NSWindow *image = testWindow();
  NSPoint point = NSMakePoint(240, 220);
  int ref = -1;
  int found = 0;
  BOOL implemented = YES;
  BOOL shaped = YES;

  [image setLevel: NSPopUpMenuWindowLevel];
  NS_DURING
    [server restrictWindow: [image windowNumber] toImage: nil];
  NS_HANDLER
    shaped = NO;
  NS_ENDHANDLER
  PASS(shaped, "a drag image's optional shape request does not raise an exception")
  NS_DURING
    found = [server findWindowAt: point windowRef: &ref
      excluding: [image windowNumber]];
  NS_HANDLER
    implemented = NO;
  NS_ENDHANDLER
  PASS(implemented, "the backend implements drag destination lookup")
  if (implemented)
    {
      PASS(found == [front windowNumber] && ref == found,
        "the drag image is excluded and the frontmost destination is returned")
      [front setIgnoresMouseEvents: YES];
      PASS([server findWindowAt: point windowRef: &ref
        excluding: [image windowNumber]] == [back windowNumber],
        "mouse-transparent windows do not obscure a drop destination")
      [front setIgnoresMouseEvents: NO];
      [front orderOut: nil];
      PASS([server findWindowAt: point windowRef: &ref
        excluding: [image windowNumber]] == [back windowNumber],
        "ordered-out windows are not drop destinations")
      [front orderFrontRegardless];
      [back orderFrontRegardless];
      PASS([server findWindowAt: point windowRef: &ref
        excluding: [image windowNumber]] == [back windowNumber],
        "raising a window changes the drop destination")
      [back orderWindow: NSWindowBelow relativeTo: [front windowNumber]];
      PASS([server findWindowAt: point windowRef: &ref
        excluding: [image windowNumber]] == [front windowNumber],
        "relative ordering changes the drop destination")
      [back setLevel: NSFloatingWindowLevel];
      PASS([server findWindowAt: point windowRef: &ref
        excluding: [image windowNumber]] == [back windowNumber],
        "window levels take precedence over normal window ordering")
      ref = -1;
      PASS([server findWindowAt: NSMakePoint(-100, -100)
        windowRef: &ref excluding: 0] == 0 && ref == 0,
        "a point outside all windows clears the destination reference")
    }
  if (implemented && shaped)
    {
      HaikuDropTarget *target = [[HaikuDropTarget alloc]
        initWithFrame: [[front contentView] bounds]];
      NSPasteboard *pasteboard = [NSPasteboard pasteboardWithName: NSDragPboard];
      NSImage *dragImage = [[NSImage alloc] initWithSize: NSMakeSize(16, 16)];
      NSEvent *down;
      NSEvent *move;
      NSEvent *up;
      NSTimeInterval time = [NSDate timeIntervalSinceReferenceDate];

      [target registerForDraggedTypes:
        [NSArray arrayWithObject: NSStringPboardType]];
      [[front contentView] addSubview: target];
      [image orderOut: nil];
      [back setLevel: NSNormalWindowLevel];
      [back setFrameOrigin: NSMakePoint(20, 180)];
      [front orderFrontRegardless];
      [pasteboard declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
      [pasteboard setString: @"Haiku palette drop" forType: NSStringPboardType];
      down = [NSEvent mouseEventWithType: NSLeftMouseDown
        location: NSMakePoint(20, 20) modifierFlags: 0 timestamp: time
        windowNumber: [back windowNumber] context: nil
        eventNumber: 1 clickCount: 1 pressure: 1];
      move = [NSEvent mouseEventWithType: NSLeftMouseDragged
        location: [back convertScreenToBase: point] modifierFlags: 0 timestamp: time
        windowNumber: [back windowNumber] context: nil
        eventNumber: 2 clickCount: 1 pressure: 1];
      up = [NSEvent mouseEventWithType: NSLeftMouseUp
        location: [back convertScreenToBase: point] modifierFlags: 0 timestamp: time
        windowNumber: [back windowNumber] context: nil
        eventNumber: 3 clickCount: 1 pressure: 0];
      /* Supply the tracking loop's movement and release without requiring
       * manual input or moving the user's pointer.
       */
      [NSApp postEvent: up atStart: YES];
      [NSApp postEvent: move atStart: YES];
      [[back contentView] dragImage: dragImage at: NSMakePoint(20, 20)
        offset: NSZeroSize event: down pasteboard: pasteboard source: target slideBack: NO];
      PASS([target dropped],
        "a cross-window drag delivers its pasteboard to the accepting view")
      [dragImage release];
      [target release];
    }
  [image close];
  [front close];
  [back close];
  [image release];
  [front release];
  [back release];
  END_SET("Haiku drag destination lookup")
  return 0;
}
#else
int main(void)
{
  START_SET("Haiku drag destination lookup")
  SKIP("requires the Haiku backend")
  END_SET("Haiku drag destination lookup")
  return 0;
}
#endif
