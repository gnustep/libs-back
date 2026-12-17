/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#include "cairo/HaikuCairoSurface.h"
#include "haiku/HaikuServer.h"
#include <limits.h>
#include <math.h>

@implementation HaikuCairoSurface
- (id) initWithDevice: (void *)device
{
  HaikuWindowDevice *window = (HaikuWindowDevice *)device;
  self = [super init];
  if (self != nil)
    {
      gsDevice = [window retain];
      [self setSize: window->frame.size];
      window->surface = self;
    }
  return self;
}
- (void) dealloc
{
  HaikuWindowDevice *window = (HaikuWindowDevice *)gsDevice;
  if (window->surface == self) window->surface = nil;
  [window release];
  [super dealloc];
}
- (NSSize) size
{
  return NSMakeSize(cairo_image_surface_get_width(_surface), cairo_image_surface_get_height(_surface));
}
- (void) setSize: (NSSize)size
{
  if (!isfinite(size.width) || !isfinite(size.height)
      || size.width < 1 || size.height < 1 || size.width > INT_MAX || size.height > INT_MAX)
    [NSException raise: NSInvalidArgumentException format: @"Invalid Haiku surface size"];
  /* Hidden windows also back NSImage drawing, which must preserve alpha. */
  cairo_surface_t *replacement = cairo_image_surface_create(CAIRO_FORMAT_ARGB32,
    (int)ceil(size.width), (int)ceil(size.height));
  if (cairo_surface_status(replacement) != CAIRO_STATUS_SUCCESS)
    {
      cairo_surface_destroy(replacement);
      [NSException raise: NSMallocException format: @"Unable to allocate Haiku backing store"];
    }
  if (_surface != NULL) cairo_surface_destroy(_surface);
  _surface = replacement;
}
- (void) flush
{
  [self handleExposeRect: NSZeroRect];
}
- (void) handleExposeRect: (NSRect)rect
{
  HaikuWindowDevice *window = (HaikuWindowDevice *)gsDevice;
  if (window->native == NULL) return;
  cairo_surface_flush(_surface);
  if (!HAIKUPresent(window->native, cairo_image_surface_get_data(_surface),
      cairo_image_surface_get_width(_surface), cairo_image_surface_get_height(_surface),
      cairo_image_surface_get_stride(_surface)))
    NSLog(@"Unable to present Haiku window %d", window->number);
}
@end
