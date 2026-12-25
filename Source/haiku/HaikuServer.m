/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#include "config.h"
#include <Foundation/Foundation.h>
#include <AppKit/AppKit.h>
#include <AppKit/AppKitExceptions.h>
#include <AppKit/DPSOperators.h>
#include "haiku/HaikuServer.h"
#include "cairo/CairoSurface.h"
#include <stdint.h>
#include <math.h>

static NSArray *runLoopModes(void)
{
  return [NSArray arrayWithObjects: NSDefaultRunLoopMode, NSConnectionReplyMode,
    NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode, nil];
}

static NSRect screenBounds(void)
{
  double x, y, w, h;
  HAIKUScreenBounds(&x, &y, &w, &h);
  return NSMakeRect(x, y, w, h);
}

static NSUInteger modifierFlags(unsigned flags)
{
  return ((flags & HAIKU_SHIFT) ? NSShiftKeyMask : 0)
    | ((flags & HAIKU_CONTROL) ? NSControlKeyMask : 0)
    | ((flags & HAIKU_OPTION) ? NSAlternateKeyMask : 0)
    | ((flags & HAIKU_COMMAND) ? NSCommandKeyMask : 0)
    | ((flags & HAIKU_CAPS) ? NSAlphaShiftKeyMask : 0);
}

static NSString *keyCharacters(const char *text, int key, const char *unmodified)
{
  unichar special = 0;
  /* Haiku Interface Kit single-byte navigation keys. */
  if (text[0] != 0 && text[1] == 0
      && (text[0] == 0x10 || (unsigned char)unmodified[0] < 0x20 || (unsigned char)text[0] >= 0x20))
    switch ((unsigned char)text[0])
      {
        case 0x10:
          if (key >= 0x02 && key <= 0x0d) special = NSF1FunctionKey + key - 0x02;
          break;
        case 0x0a: special = NSCarriageReturnCharacter; break;
        case 0x01: special = NSHomeFunctionKey; break;
        case 0x04: special = NSEndFunctionKey; break;
        case 0x05: special = NSInsertFunctionKey; break;
        case 0x0b: special = NSPageUpFunctionKey; break;
        case 0x0c: special = NSPageDownFunctionKey; break;
        case 0x1c: special = NSLeftArrowFunctionKey; break;
        case 0x1d: special = NSRightArrowFunctionKey; break;
        case 0x1e: special = NSUpArrowFunctionKey; break;
        case 0x1f: special = NSDownArrowFunctionKey; break;
        case 0x7f: special = NSDeleteFunctionKey; break;
      }
  if (special != 0)
    return [NSString stringWithCharacters: &special length: 1];
  return [NSString stringWithUTF8String: text] ?: @"";
}

@implementation HaikuWindowDevice
- (void) dealloc
{
  HAIKUDestroyWindow(native);
  [super dealloc];
}
@end

@implementation HaikuServer
+ (void) initializeBackend
{
  [GSDisplayServer setDefaultServerClass: self];
}

- (HaikuWindowDevice *) device: (int)number
{
  return [_windows objectForKey: [NSNumber numberWithInt: number]];
}

- (void) recordWindow: (int)win operation: (int)op relativeTo: (int)other
{
  NSNumber *number = [NSNumber numberWithInt: win];
  HaikuWindowDevice *device = [self device: win];
  NSUInteger index;

  [_windowOrder removeObject: number];
  if (op == NSWindowOut || device == nil)
    return;

  index = [_windowOrder indexOfObject: [NSNumber numberWithInt: other]];
  if (index != NSNotFound && [self windowlevel: other] == device->level)
    {
      if (op == NSWindowBelow)
        index++;
    }
  else
    {
      for (index = 0; index < [_windowOrder count]; index++)
        {
          int level = [self windowlevel: [[_windowOrder objectAtIndex: index] intValue]];
          if (level < device->level
            || (level == device->level && op == NSWindowAbove))
            break;
        }
    }
  [_windowOrder insertObject: number atIndex: index];
}

- (id) initWithAttributes: (NSDictionary *)attributes
{
  self = [super initWithAttributes: attributes];
  if (self != nil)
    {
      _display = HAIKUOpenDisplay();
      if (_display == NULL)
        {
          [self release];
          [NSException raise: NSWindowServerCommunicationException
            format: @"Unable to connect to the Haiku application server"];
          return nil;
        }
      _windows = [NSMutableDictionary new];
      _windowOrder = [NSMutableArray new];
      _nextWindow = 1;
      _nativeDecorations = [[NSUserDefaults standardUserDefaults]
        boolForKey: @"GSBackHandlesWindowDecorations"];
      _runLoop = [[NSRunLoop currentRunLoop] retain];
      NSEnumerator *enumerator = [runLoopModes() objectEnumerator];
      NSString *mode;
      while ((mode = [enumerator nextObject]) != nil)
        [_runLoop addEvent: (void *)(intptr_t)HAIKUEventDescriptor(_display)
          type: ET_RDESC watcher: (id<RunLoopEvents>)self forMode: mode];
    }
  return self;
}

- (void) closeServer
{
  if (_display != NULL)
    {
      NSEnumerator *enumerator = [runLoopModes() objectEnumerator];
      NSString *mode;
      while ((mode = [enumerator nextObject]) != nil)
        [_runLoop removeEvent: (void *)(intptr_t)HAIKUEventDescriptor(_display)
          type: ET_RDESC forMode: mode all: YES];
      enumerator = [_windows objectEnumerator];
      HaikuWindowDevice *device;
      while ((device = [enumerator nextObject]) != nil)
        {
          HAIKUDestroyWindow(device->native);
          device->native = NULL;
        }
      [_windows removeAllObjects];
      [_windowOrder removeAllObjects];
      HAIKUCloseDisplay(_display);
      _display = NULL;
    }
}

- (void) dealloc
{
  [self closeServer];
  [_windows release];
  [_windowOrder release];
  [_runLoop release];
  [super dealloc];
}

- (BOOL) handlesWindowDecorations { return _nativeDecorations; }
- (BOOL) appOwnsMiniwindow { return NO; }
- (NSArray *) screenList { return [NSArray arrayWithObject: [NSNumber numberWithInt: 0]]; }
- (NSRect) boundsForScreen: (int)screen
{ return screen == 0 ? screenBounds() : NSZeroRect; }
- (NSSize) resolutionForScreen: (int)screen { return NSMakeSize(72, 72); }
- (NSWindowDepth) windowDepthForScreen: (int)screen { return NSBestDepth(NSDeviceRGBColorSpace, 8, 24, NO, NULL); }
- (const NSWindowDepth *) availableDepthsForScreen: (int)screen
{
  NSWindowDepth *depths = NSZoneMalloc(NSDefaultMallocZone(), 2 * sizeof(NSWindowDepth));
  depths[0] = [self windowDepthForScreen: screen]; depths[1] = 0;
  return depths;
}
- (void *) serverDevice { return _display; }
- (void *) windowDevice: (int)win { return [self device: win]; }
- (void) beep { HAIKUBeep(); }

- (int) window: (NSRect)frame : (NSBackingStoreType)type
  : (unsigned int)style : (int)screen
{
  HaikuWindowDevice *device = [HaikuWindowDevice new];
  NSRect bounds = screenBounds();
  frame.size.width = MAX(1, ceil(frame.size.width));
  frame.size.height = MAX(1, ceil(frame.size.height));
  device->number = _nextWindow++;
  device->frame = frame;
  device->minimum = NSMakeSize(1, 1);
  device->maximum = NSMakeSize(100000, 100000);
  device->native = HAIKUCreateWindow(_display, device->number, frame.origin.x,
    NSMaxY(bounds) - NSMaxY(frame), frame.size.width, frame.size.height);
  if (device->native == NULL)
    {
      [device release];
      [NSException raise: NSWindowServerCommunicationException
        format: @"Unable to create a Haiku window"];
      return 0;
    }
  if (_nativeDecorations) HAIKUSetStyle(device->native, style);
  [_windows setObject: device forKey: [NSNumber numberWithInt: device->number]];
  [self _setWindowOwnedByServer: device->number];
  int number = device->number;
  [device release];
  return number;
}
- (void) termwindow: (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device == nil) return;
  HAIKUDestroyWindow(device->native);
  device->native = NULL;
  [_windows removeObjectForKey: [NSNumber numberWithInt: win]];
  [_windowOrder removeObject: [NSNumber numberWithInt: win]];
}
- (void) titlewindow: (NSString *)title : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil) HAIKUSetTitle(device->native, [title UTF8String]);
}
- (void) orderwindow: (int)op : (int)other : (int)win
{
  HaikuWindowDevice *device = [self device: win], *relative = [self device: other];
  if (device != nil)
    {
      int order = op == NSWindowOut ? HAIKU_WINDOW_OUT
        : (op == NSWindowBelow ? HAIKU_WINDOW_BELOW : HAIKU_WINDOW_ABOVE);
      HAIKUOrderWindow(device->native, order, relative ? relative->native : NULL);
      [self recordWindow: win operation: op relativeTo: other];
    }
}
- (void) placewindow: (NSRect)rect : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device == nil) return;
  device->frame = rect;
  HAIKUSetFrame(device->native, rect.origin.x, NSMaxY(screenBounds()) - NSMaxY(rect),
    rect.size.width, rect.size.height);
}
- (void) movewindow: (NSPoint)point : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil) { NSRect frame = device->frame; frame.origin = point; [self placewindow: frame : win]; }
}
- (NSRect) windowbounds: (int)win
{
  HaikuWindowDevice *device = [self device: win];
  return device ? device->frame : NSZeroRect;
}
- (void) setWindowdevice: (int)win forContext: (NSGraphicsContext *)context
{
  HaikuWindowDevice *device = [self device: win];
  if (device == nil) return;
  GSSetDevice(context, device, 0, device->frame.size.height);
  DPSinitmatrix(context);
  DPSinitclip(context);
}
- (void) flushwindowrect: (NSRect)rect : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil) [device->surface handleExposeRect: rect];
}
- (void) setinputfocus: (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil) HAIKUActivateWindow(device->native);
}
- (void) miniwindow: (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil) HAIKUMiniaturizeWindow(device->native);
}
- (void) setminsize: (NSSize)size : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device == nil) return;
  device->minimum = size;
  HAIKUSetSizeLimits(device->native, MAX(1, size.width), MAX(1, size.height),
    device->maximum.width, device->maximum.height);
}
- (void) setmaxsize: (NSSize)size : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device == nil) return;
  device->maximum = size;
  HAIKUSetSizeLimits(device->native, device->minimum.width, device->minimum.height,
    MAX(1, size.width), MAX(1, size.height));
}
- (int) windowdepth: (int)win { return [self windowDepthForScreen: 0]; }
- (int) windowlevel: (int)win { HaikuWindowDevice *d = [self device: win]; return d ? d->level : 0; }
- (void) setwindowlevel: (int)level : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (device != nil)
    {
      device->level = level;
      HAIKUSetLevel(device->native, level > NSNormalWindowLevel, level >= NSMainMenuWindowLevel);
      if ([_windowOrder containsObject: [NSNumber numberWithInt: win]])
        [self recordWindow: win operation: NSWindowAbove relativeTo: 0];
    }
}
- (void) styleoffsets: (float *)l : (float *)r : (float *)t : (float *)b : (unsigned int)style
{ *l = *r = *t = *b = 0; }
- (void) stylewindow: (unsigned int)style : (int)win
{
  HaikuWindowDevice *device = [self device: win];
  if (_nativeDecorations && device != nil) HAIKUSetStyle(device->native, style);
}
- (void) windowbacking: (NSBackingStoreType)type : (int)win {} // Always buffered.
- (void) setresizeincrements: (NSSize)size : (int)win {}
- (void) docedited: (int)edited : (int)win {}
- (void) setinputstate: (int)state : (int)win {}
- (NSPoint) mouselocation
{
  double x, y;
  HAIKUMouseLocation(&x, &y);
  return NSMakePoint(x, NSMaxY(screenBounds()) - 1 - y);
}
- (NSPoint) mouseLocationOnScreen: (int)screen window: (int *)win
{
  NSPoint point = [self mouselocation];
  if (win != NULL)
    [self findWindowAt: point windowRef: win excluding: 0];
  return point;
}

- (NSArray *) windowlist
{
  return [NSArray arrayWithArray: _windowOrder];
}

- (void) restrictWindow: (int)win toImage: (NSImage *)image
{
  /* Native windows are rectangular.  The drag image can still be drawn
   * without an optional shape mask.
   */
}

- (int) findWindowAt: (NSPoint)point windowRef: (int *)windowRef excluding: (int)excluded
{
  NSEnumerator *enumerator = [_windowOrder objectEnumerator];
  NSNumber *number;

  if (windowRef != NULL)
    *windowRef = 0;
  while ((number = [enumerator nextObject]) != nil)
    {
      int win = [number intValue];
      NSWindow *window = [NSApp windowWithWindowNumber: win];
      if (win != excluded && window != nil && [window isVisible]
        && ![window isMiniaturized] && ![window ignoresMouseEvents]
        && NSPointInRect(point, [self windowbounds: win]))
        {
          if (windowRef != NULL)
            *windowRef = win;
          return win;
        }
    }
  return 0;
}

- (BOOL) capturemouse: (int)win { return NO; } // MouseDown already captures drags.
- (void) releasemouse {}
- (void) setParentWindow: (int)parent forChildWindow: (int)child {}
- (void) imagecursor: (NSPoint)hotspot : (NSImage *)image : (void **)cursor
{ *cursor = (void *)(intptr_t)1; }
- (void) recolorcursor: (NSColor *)foreground : (NSColor *)background : (void *)cursor {}
- (void) standardcursor: (int)style : (void **)cursor
{ *cursor = (void *)(intptr_t)(style == GSIBeamCursor ? 2 : 1); }
- (void) setcursor: (void *)cursor { HAIKUSetCursor((intptr_t)cursor == 2); }
- (void) freecursor: (void *)cursor {}
- (void) hidecursor { HAIKUHideCursor(1); }
- (void) showcursor { HAIKUHideCursor(0); }

- (void) receivedEvent: (void *)data type: (RunLoopEventType)type
  extra: (void *)extra forMode: (NSString *)mode
{
  HAIKUEvent native;
  while (_display != NULL && HAIKUNextEvent(_display, &native))
    {
      if (native.type == HAIKU_QUIT) { [NSApp terminate: self]; continue; }
      HaikuWindowDevice *device = [self device: native.window];
      if (device == nil) continue; // Ignore callbacks queued before destruction.
      NSEvent *event = nil;
      NSPoint location = NSMakePoint(native.x, native.y);
      NSUInteger flags = modifierFlags(native.modifiers);
      if (native.type <= HAIKU_MOUSE_MOVED)
        {
          NSEventType kind = NSMouseMoved;
          int button = (native.buttons & 1) ? 0 : ((native.buttons & 2) ? 1 : 2);
          if (native.type == HAIKU_MOUSE_DOWN)
            kind = button == 0 ? NSLeftMouseDown : (button == 1 ? NSRightMouseDown : NSOtherMouseDown);
          else if (native.type == HAIKU_MOUSE_UP)
            kind = button == 0 ? NSLeftMouseUp : (button == 1 ? NSRightMouseUp : NSOtherMouseUp);
          else if (native.buttons != 0)
            kind = button == 0 ? NSLeftMouseDragged : (button == 1 ? NSRightMouseDragged : NSOtherMouseDragged);
          event = [NSEvent mouseEventWithType: kind location: location modifierFlags: flags
            timestamp: native.time windowNumber: native.window context: nil
            eventNumber: 0 clickCount: native.clicks pressure: native.type == HAIKU_MOUSE_UP ? 0 : 1
            buttonNumber: button deltaX: 0 deltaY: 0 deltaZ: 0];
        }
      else if (native.type == HAIKU_KEY_DOWN || native.type == HAIKU_KEY_UP || native.type == HAIKU_FLAGS)
        {
          NSString *characters = keyCharacters(native.text, native.key, native.unmodified);
          event = [NSEvent keyEventWithType: native.type == HAIKU_FLAGS ? NSFlagsChanged
            : (native.type == HAIKU_KEY_DOWN ? NSKeyDown : NSKeyUp)
            location: NSZeroPoint modifierFlags: flags timestamp: native.time
            windowNumber: native.window context: nil characters: characters
            charactersIgnoringModifiers: keyCharacters(native.unmodified, native.key, native.unmodified) isARepeat: native.repeat keyCode: native.key];
        }
      else if (native.type == HAIKU_SCROLL)
        event = [NSEvent mouseEventWithType: NSScrollWheel location: location modifierFlags: flags
          timestamp: native.time windowNumber: native.window context: nil eventNumber: 0
          clickCount: 0 pressure: 0 buttonNumber: 0 deltaX: native.deltaX deltaY: native.deltaY deltaZ: 0];
      else
        {
          short subtype = GSAppKitWindowClose;
          NSInteger first = 0, second = 0;
          if (native.type == HAIKU_MOVED || native.type == HAIKU_RESIZED)
            {
              /* A looper callback can be older than a later AppKit move or
                 resize. Read the current native frame rather than replaying
                 that stale snapshot back into NSWindow. */
              HAIKUGetFrame(device->native, &native.x, &native.y,
                &native.width, &native.height);
              NSRect frame = NSMakeRect(native.x, NSMaxY(screenBounds()) - native.y - native.height,
                native.width, native.height);
              NSWindow *window = [NSApp windowWithWindowNumber: native.window];
              NSRect oldFrame = window != nil ? [window frame] : device->frame;
              if (NSEqualRects(frame, oldFrame)) continue;
              BOOL resized = !NSEqualSizes(frame.size, oldFrame.size);
              device->frame = frame;
              location = frame.origin;
              subtype = resized ? GSAppKitWindowResized : GSAppKitWindowMoved;
              first = resized ? frame.size.width : frame.origin.x;
              second = resized ? frame.size.height : frame.origin.y;
            }
          else if (native.type == HAIKU_MINIMIZE)
            subtype = native.active ? GSAppKitWindowMiniaturize : GSAppKitWindowDeminiaturize;
          else if (native.type == HAIKU_FOCUS)
            {
              /* Activation callbacks cross threads. Replaying an old FocusIn
               * makes AppKit call setinputfocus: and reactivate that window,
               * producing another callback and flashing overlapping windows.
               */
              if (native.active != HAIKUWindowIsActive(device->native)) continue;
              if (native.active)
                [self recordWindow: native.window operation: NSWindowAbove relativeTo: 0];
              subtype = native.active ? GSAppKitWindowFocusIn : GSAppKitWindowFocusOut;
            }
          event = [NSEvent otherEventWithType: NSAppKitDefined location: location modifierFlags: flags
            timestamp: native.time windowNumber: native.window context: nil subtype: subtype data1: first data2: second];
          /* Deliver checked native state immediately. Posting focus events to
           * another queue would allow them to become stale again before AppKit
           * handles them and requests native focus in response. */
          if (native.type == HAIKU_MOVED || native.type == HAIKU_RESIZED
            || native.type == HAIKU_FOCUS)
            { [[NSApp windowWithWindowNumber: native.window] sendEvent: event]; continue; }
        }
      if (event != nil) [self postEvent: event atStart: NO];
    }
}
@end
