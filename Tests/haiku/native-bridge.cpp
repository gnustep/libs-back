/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 * Requires a running Haiku app_server. See README.md for build commands.
 */
#include "haiku/HaikuBridge.h"
#include <Application.h>
#include <Window.h>
#include <assert.h>

static bool hidden(BWindow *window)
{
  assert(window->Lock());
  bool result = window->IsHidden();
  window->Unlock();
  return result;
}

int main()
{
  HAIKUDisplay *display = HAIKUOpenDisplay();
  assert(display != NULL);
  HAIKUWindow *window = HAIKUCreateWindow(display, 1, 50, 50, 160, 100);
  assert(window != NULL);
  assert(be_app->Lock());
  assert(be_app->CountWindows() == 1);
  BWindow *native = be_app->WindowAt(0);
  be_app->Unlock();
  assert(native != NULL && hidden(native));

  HAIKUSetStyle(window, 1 | 2 | 4 | 8);
  assert(native->Lock());
  assert(native->Look() == B_TITLED_WINDOW_LOOK);
  assert((native->Flags() & (B_NOT_CLOSABLE | B_NOT_RESIZABLE | B_NOT_MINIMIZABLE)) == 0);
  native->Unlock();
  HAIKUSetStyle(window, 0);
  assert(native->Lock());
  assert(native->Look() == B_NO_BORDER_WINDOW_LOOK);
  assert(native->Flags() & B_NOT_RESIZABLE);
  native->Unlock();

  HAIKUOrderWindow(window, HAIKU_WINDOW_ABOVE, NULL);
  assert(!hidden(native));
  HAIKUOrderWindow(window, HAIKU_WINDOW_OUT, NULL);
  assert(hidden(native));
  HAIKUOrderWindow(window, HAIKU_WINDOW_BELOW, NULL);
  assert(!hidden(native));
  HAIKUOrderWindow(window, HAIKU_WINDOW_ABOVE, NULL);
  assert(!hidden(native));

  HAIKUSetFrame(window, 60, 70, 180, 110);
  double x, y, width, height;
  HAIKUGetFrame(window, &x, &y, &width, &height);
  assert(x == 60 && y == 70 && width == 180 && height == 110);

  HAIKUDestroyWindow(window);
  HAIKUCloseDisplay(display);
  return 0;
}
