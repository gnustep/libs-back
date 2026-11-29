/* The icon published in _NET_WM_ICON is copied onto every window and kept by
 * the X server for each of them, so a large application icon is reduced to
 * a size a window manager can use, keeping its proportions and colors.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>

@interface NSObject (NetIcon)
- (BOOL) _createNetIcon: (NSImage*)image
		 result: (long**)pixeldata
		   size: (int*)size;
@end

static NSImage *
icon(int w, int h)
{
  NSBitmapImageRep *rep;
  NSImage *image;
  unsigned char *data;
  int x, y;

  rep = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes: NULL
    pixelsWide: w
    pixelsHigh: h
    bitsPerSample: 8
    samplesPerPixel: 4
    hasAlpha: YES
    isPlanar: NO
    colorSpaceName: NSDeviceRGBColorSpace
    bytesPerRow: 0
    bitsPerPixel: 32];
  data = [rep bitmapData];
  for (y = 0; y < h; y++)
    {
      for (x = 0; x < w; x++)
	{
	  unsigned char *p = data + y * [rep bytesPerRow] + x * 4;

	  p[0] = (x < w / 2) ? 255 : 0;
	  p[1] = 0;
	  p[2] = (x < w / 2) ? 0 : 255;
	  p[3] = 255;
	}
    }
  image = [[NSImage alloc] initWithSize: NSMakeSize(w, h)];
  [image addRepresentation: rep];
  return image;
}

int
main(int argc, const char **argv)
{
  START_SET("net wm icon")

  extern void	initialize_gnustep_backend(void);
  GSDisplayServer *srv = nil;
  long		*pixels = NULL;
  int		size = 0;

  if (getenv("DISPLAY") == NULL || *getenv("DISPLAY") == '\0')
    {
      SKIP("no window server available")
    }

  NS_DURING
    {
      initialize_gnustep_backend();
      srv = [GSDisplayServer serverWithAttributes: nil];
    }
  NS_HANDLER
    {
      NSLog(@"the display server did not start: %@", localException);
      SKIP("It looks like the GNUstep backend is not installed")
    }
  NS_ENDHANDLER

  if (srv == nil || [srv isMemberOfClass: [GSDisplayServer class]])
    {
      SKIP("no concrete display server")
    }
  [GSDisplayServer setCurrentServer: srv];

  PASS([(id)srv _createNetIcon: icon(512, 256) result: &pixels size: &size]
    && pixels != NULL && size == 2 + 128 * 64
    && pixels[0] == 128 && pixels[1] == 64,
    "a large icon is reduced and keeps its proportions");
  PASS(pixels != NULL && size == 2 + 128 * 64
    && (pixels[2] & 0xffffffff) == 0xffff0000
    && (pixels[2 + 127] & 0xffffffff) == 0xff0000ff,
    "the reduced icon keeps the colors of the original");
  free(pixels);

  pixels = NULL;
  PASS([(id)srv _createNetIcon: icon(32, 48) result: &pixels size: &size]
    && pixels != NULL && size == 2 + 32 * 48
    && pixels[0] == 32 && pixels[1] == 48
    && (pixels[2] & 0xffffffff) == 0xffff0000,
    "an icon that is small enough is published as it is");
  free(pixels);

  END_SET("net wm icon")

  return 0;
}

#else

int
main(int argc, const char **argv)
{
  START_SET("net wm icon")
    SKIP("back is not built with the x11 server")
  END_SET("net wm icon")
  return 0;
}

#endif
