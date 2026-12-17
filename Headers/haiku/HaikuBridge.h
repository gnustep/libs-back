/* GNUstep Haiku bridge. Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 * This header deliberately exposes no C++ or Haiku types to Objective-C.
 */
#ifndef GS_HAIKU_BRIDGE_H
#define GS_HAIKU_BRIDGE_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef struct HAIKUDisplay HAIKUDisplay;
typedef struct HAIKUWindow HAIKUWindow;
enum HAIKUEventType {
  HAIKU_MOUSE_DOWN, HAIKU_MOUSE_UP, HAIKU_MOUSE_MOVED,
  HAIKU_KEY_DOWN, HAIKU_KEY_UP, HAIKU_FLAGS, HAIKU_SCROLL,
  HAIKU_MOVED, HAIKU_RESIZED, HAIKU_FOCUS, HAIKU_MINIMIZE, HAIKU_CLOSE, HAIKU_QUIT
};
enum HAIKUModifiers {
  HAIKU_SHIFT = 1, HAIKU_CONTROL = 2, HAIKU_OPTION = 4,
  HAIKU_COMMAND = 8, HAIKU_CAPS = 16
};
enum HAIKUWindowOrder {
  HAIKU_WINDOW_BELOW = -1, HAIKU_WINDOW_OUT = 0, HAIKU_WINDOW_ABOVE = 1
};
typedef struct {
  int type, window, buttons, clicks, key, repeat, active;
  unsigned modifiers;
  double time, x, y, width, height, deltaX, deltaY;
  char text[64], unmodified[64];
} HAIKUEvent;

HAIKUDisplay *HAIKUOpenDisplay(void);
void HAIKUCloseDisplay(HAIKUDisplay *display);
int HAIKUEventDescriptor(HAIKUDisplay *display);
int HAIKUNextEvent(HAIKUDisplay *display, HAIKUEvent *event);
void HAIKUScreenBounds(double *x, double *y, double *width, double *height);
HAIKUWindow *HAIKUCreateWindow(HAIKUDisplay *display, int number,
  double x, double y, double width, double height);
void HAIKUDestroyWindow(HAIKUWindow *window);
void HAIKUOrderWindow(HAIKUWindow *window, int order, HAIKUWindow *relative);
/* Style bits match the stable NSWindow style mask: titled=1, closable=2,
 * miniaturizable=4, resizable=8. Frame coordinates describe the client area. */
void HAIKUSetStyle(HAIKUWindow *window, unsigned style);
void HAIKUSetTitle(HAIKUWindow *window, const char *title);
void HAIKUSetFrame(HAIKUWindow *window, double x, double y,
  double width, double height);
void HAIKUGetFrame(HAIKUWindow *window, double *x, double *y,
  double *width, double *height);
int HAIKUWindowIsActive(HAIKUWindow *window);
void HAIKUActivateWindow(HAIKUWindow *window);
void HAIKUMiniaturizeWindow(HAIKUWindow *window);
void HAIKUSetSizeLimits(HAIKUWindow *window, double minWidth, double minHeight,
  double maxWidth, double maxHeight);
/* Copy the RGB channels of a native-endian Cairo RGB24/ARGB32 image,
 * respecting both strides. Native windows are opaque.
 * The caller retains its source; presentation never reads it after return.
 */
int HAIKUPresent(HAIKUWindow *window, const unsigned char *pixels,
  int width, int height, int stride);
void HAIKUMouseLocation(double *x, double *y);
void HAIKUSetLevel(HAIKUWindow *window, int floating, int avoidsFocus);
void HAIKUBeep(void);
void HAIKUSetCursor(int textCursor);
void HAIKUHideCursor(int hidden);
#ifdef __cplusplus
}
#endif
#endif
