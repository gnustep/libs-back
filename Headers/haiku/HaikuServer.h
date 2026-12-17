/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#ifndef GS_HAIKU_SERVER_H
#define GS_HAIKU_SERVER_H
#include <GNUstepGUI/GSDisplayServer.h>
#include "haiku/HaikuBridge.h"

@class NSRunLoop;

/* All Objective-C state is confined to the GNUstep application thread.
 * Surfaces retain their device records; native windows can be closed first.
 */
@interface HaikuWindowDevice : NSObject
{
@public
  HAIKUWindow *native;
  NSRect frame;
  NSSize minimum, maximum;
  int number, level;
  id surface; /* non-owning: the surface retains this record */
}
@end

@interface HaikuServer : GSDisplayServer
{
  HAIKUDisplay *_display;
  NSMutableDictionary *_windows;
  NSMutableArray *_windowOrder;
  NSRunLoop *_runLoop;
  int _nextWindow;
  BOOL _nativeDecorations;
}
@end
#endif
