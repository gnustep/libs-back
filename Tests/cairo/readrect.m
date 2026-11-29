/* Reading back a rect that reaches past the drawing surface answers only the
 * part that is inside it, with the pixels where they were drawn, instead of
 * a larger image with the content shifted by the missing part.
 *
 * It needs a running window server to load the backend at all, so it skips
 * cleanly when there is none, and it guards on the cairo graphics backend.
 */
#import <Foundation/NSObject.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_GRAPHICS) && defined(GRAPHICS_cairo) \
  && BUILD_GRAPHICS == GRAPHICS_cairo

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

#define WIDE 8
#define HIGH 8

static NSBitmapImageRep *
makeRep(void)
{
  return AUTORELEASE([[NSBitmapImageRep alloc]
    initWithBitmapDataPlanes: NULL
                  pixelsWide: WIDE
                  pixelsHigh: HIGH
               bitsPerSample: 8
             samplesPerPixel: 4
                    hasAlpha: YES
                    isPlanar: NO
              colorSpaceName: NSDeviceRGBColorSpace
                 bytesPerRow: 0
                bitsPerPixel: 0]);
}

int
main(int argc, const char **argv)
{
  START_SET("read rect past the surface")

  NSBitmapImageRep *rep;
  NSGraphicsContext *ctxt;
  NSDictionary *dict;
  NSData *data;
  NSSize size;
  const unsigned char *bytes;
  BOOL allRed;
  int i;

  NS_DURING
    {
      [NSApplication sharedApplication];
      if (nil == GSCurrentServer())
	{
	  SKIP("no window server available")
	}
    }
  NS_HANDLER
    {
      SKIP("It looks like the GNUstep backend is not installed")
    }
  NS_ENDHANDLER

  rep = makeRep();
  memset([rep bitmapData], 0, [rep bytesPerRow] * HIGH);
  ctxt = [NSGraphicsContext graphicsContextWithBitmapImageRep: rep];
  [NSGraphicsContext saveGraphicsState];
  [NSGraphicsContext setCurrentContext: ctxt];
  [[NSColor redColor] set];
  NSRectFill(NSMakeRect(0, 0, WIDE, HIGH / 2));
  [ctxt flushGraphics];

  dict = [ctxt GSReadRect: NSMakeRect(0, -HIGH / 2, WIDE, HIGH)];
  [NSGraphicsContext restoreGraphicsState];

  size = [[dict objectForKey: @"Size"] sizeValue];
  PASS(size.width == WIDE && size.height == HIGH / 2,
    "a rect below the surface is cut to the surface");

  data = [dict objectForKey: @"Data"];
  bytes = [data bytes];
  allRed = ([data length] == WIDE * HIGH / 2 * 4);
  for (i = 0; allRed && i < WIDE * HIGH / 2; i++)
    {
      if (bytes[i * 4] != 255 || bytes[i * 4 + 1] != 0
	|| bytes[i * 4 + 2] != 0 || bytes[i * 4 + 3] != 255)
	{
	  allRed = NO;
	}
    }
  PASS(allRed, "the pixels that are read are the ones that were drawn");

  END_SET("read rect past the surface")

  return 0;
}

#else

int
main(int argc, const char **argv)
{
  START_SET("read rect past the surface")
    SKIP("back is not built with the cairo graphics backend")
  END_SET("read rect past the surface")
  return 0;
}

#endif
