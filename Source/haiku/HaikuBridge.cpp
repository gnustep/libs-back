/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#include "haiku/HaikuBridge.h"
#include "HaikuEventQueue.h"
#include <Application.h>
#include <Bitmap.h>
#include <Beep.h>
#include <image.h>
#include <stdio.h>
#include <Cursor.h>
#include <InterfaceDefs.h>
#include <Message.h>
#include <Messenger.h>
#include <OS.h>
#include <Screen.h>
#include <View.h>
#include <Window.h>
#include <algorithm>
#include <string.h>

struct HAIKUDisplay {
  HaikuEventQueue queue;
  sem_id ready;
  thread_id thread;
  status_t status;
  BApplication *application;
  bool ownsApplication;
  char signature[80];
};

static unsigned eventModifiers()
{
  uint32 flags = modifiers();
  return ((flags & B_SHIFT_KEY) ? HAIKU_SHIFT : 0)
    | ((flags & B_CONTROL_KEY) ? HAIKU_CONTROL : 0)
    | ((flags & B_OPTION_KEY) ? HAIKU_OPTION : 0)
    | ((flags & B_COMMAND_KEY) ? HAIKU_COMMAND : 0)
    | ((flags & B_CAPS_LOCK) ? HAIKU_CAPS : 0);
}

static void enqueue(HAIKUDisplay *display, HAIKUEvent event)
{
  event.time = system_time() / 1000000.0;
  event.modifiers = eventModifiers();
  display->queue.push(event);
}

class HaikuApplication : public BApplication {
  HAIKUDisplay *display;
public:
  explicit HaikuApplication(HAIKUDisplay *d)
    : BApplication(d->signature), display(d) {}
  void ReadyToRun()
  {
    // Publish the display only after the native application loop is ready.
    release_sem(display->ready);
  }
  bool QuitRequested()
  {
    HAIKUEvent event = {};
    event.type = HAIKU_QUIT;
    enqueue(display, event);
    return false;
  }
  void MessageReceived(BMessage *message)
  {
    if (message->what == 'gsqt')
      Quit();
    else
      BApplication::MessageReceived(message);
  }
};

static int32 applicationThread(void *argument)
{
  HAIKUDisplay *display = static_cast<HAIKUDisplay *>(argument);
  HaikuApplication *application = new HaikuApplication(display);
  display->application = application;
  display->status = application->InitCheck();
  if (display->status == B_OK)
    application->Run();
  else
    release_sem(display->ready);
  delete application;
  return 0;
}

struct HAIKUWindow : public BWindow {
  HAIKUDisplay *display;
  int number;
  BBitmap *bitmap;
  BView *content;
  bool shown;
  bool requestedActivation;
  HAIKUWindow(HAIKUDisplay *d, int n, BRect frame);
  ~HAIKUWindow() { delete bitmap; }
  HAIKUEvent event(int type)
  {
    HAIKUEvent e = {};
    e.type = type;
    e.window = number;
    return e;
  }
  bool QuitRequested()
  {
    enqueue(display, event(HAIKU_CLOSE));
    return false; // AppKit decides whether closing is allowed.
  }
  void FrameMoved(BPoint point)
  {
    HAIKUEvent e = event(HAIKU_MOVED);
    e.x = point.x; e.y = point.y;
    e.width = Bounds().Width() + 1; e.height = Bounds().Height() + 1;
    enqueue(display, e);
  }
  void FrameResized(float width, float height)
  {
    HAIKUEvent e = event(HAIKU_RESIZED);
    e.x = Frame().left; e.y = Frame().top;
    e.width = width + 1; e.height = height + 1;
    enqueue(display, e);
  }
  void Minimize(bool minimize)
  {
    bool wasMinimized = IsMinimized();
    BWindow::Minimize(minimize);
    if (wasMinimized != IsMinimized())
      {
        HAIKUEvent e = event(HAIKU_MINIMIZE);
        e.active = IsMinimized();
        enqueue(display, e);
      }
  }
  void WindowActivated(bool active)
  {
    /* AppKit already knows about focus it requested. Echoing that request
     * back can race a subsequent request for another window. */
    if (active && requestedActivation)
      { requestedActivation = false; return; }
    HAIKUEvent e = event(HAIKU_FOCUS);
    e.active = active;
    enqueue(display, e);
  }
  void DispatchMessage(BMessage *message, BHandler *handler)
  {
    if (message->what == B_MODIFIERS_CHANGED)
      enqueue(display, event(HAIKU_FLAGS));
    BWindow::DispatchMessage(message, handler);
  }
  void activateFromAppKit()
  {
    if (!IsActive())
      {
        requestedActivation = true;
        Activate(true);
      }
  }
  void send(HAIKUEvent e) { enqueue(display, e); }
  void draw(BRect rect)
  {
    if (bitmap != NULL)
      content->DrawBitmap(bitmap, rect, rect);
  }
};

class HaikuView : public BView {
  HAIKUWindow *owner;
  uint32 lastButtons;
  void mouse(int type, BPoint point)
  {
    HAIKUEvent e = owner->event(type);
    /* Motion messages need not repeat the button mask. Losing it would
       turn a drag into a move and its release into an "other mouse up",
       leaving AppKit's titlebar/resize tracking loop waiting forever. */
    int32 buttons = type == HAIKU_MOUSE_UP ? 0 : lastButtons;
    int32 clicks = 1;
    BMessage *message = owner->CurrentMessage();
    if (message != NULL)
      {
        message->FindInt32("buttons", &buttons);
        message->FindInt32("clicks", &clicks);
      }
    uint32 changed = lastButtons ^ static_cast<uint32>(buttons);
    e.buttons = type == HAIKU_MOUSE_MOVED ? buttons : changed;
    e.clicks = clicks;
    e.x = point.x;
    e.y = Bounds().Height() - point.y;
    lastButtons = buttons;
    owner->send(e);
  }
  void key(int type, const char *bytes, int32 length)
  {
    HAIKUEvent e = owner->event(type);
    int32 key = 0, repeat = 0;
    BMessage *message = owner->CurrentMessage();
    if (message != NULL)
      {
        message->FindInt32("key", &key);
        message->FindInt32("be:key_repeat", &repeat);
      }
    e.key = key; e.repeat = repeat > 0;
    size_t size = std::min(static_cast<size_t>(length), sizeof(e.text) - 1);
    memcpy(e.text, bytes, size);
    e.text[size] = 0;
    memcpy(e.unmodified, e.text, sizeof(e.text));
    int32 raw = 0;
    if (message != NULL && message->FindInt32("raw_char", &raw) == B_OK
        && raw > 0 && raw < 0x110000 && !(raw >= 0xd800 && raw <= 0xdfff))
      {
        if (raw < 0x80) { e.unmodified[0] = raw; e.unmodified[1] = 0; }
        else if (raw < 0x800)
          { e.unmodified[0] = 0xc0 | (raw >> 6); e.unmodified[1] = 0x80 | (raw & 63); e.unmodified[2] = 0; }
        else if (raw < 0x10000)
          {
            e.unmodified[0] = 0xe0 | (raw >> 12); e.unmodified[1] = 0x80 | ((raw >> 6) & 63);
            e.unmodified[2] = 0x80 | (raw & 63); e.unmodified[3] = 0;
          }
        else
          {
            e.unmodified[0] = 0xf0 | (raw >> 18); e.unmodified[1] = 0x80 | ((raw >> 12) & 63);
            e.unmodified[2] = 0x80 | ((raw >> 6) & 63); e.unmodified[3] = 0x80 | (raw & 63); e.unmodified[4] = 0;
          }
      }
    owner->send(e);
  }
public:
  explicit HaikuView(HAIKUWindow *w)
    : BView(w->Bounds(), "GNUstep content", B_FOLLOW_ALL,
        B_WILL_DRAW | B_FRAME_EVENTS | B_NAVIGABLE), owner(w), lastButtons(0)
  { SetViewColor(B_TRANSPARENT_COLOR); }
  void Draw(BRect rect) { owner->draw(rect); }
  void MouseDown(BPoint point)
  {
    MakeFocus(true);
    SetMouseEventMask(B_POINTER_EVENTS, B_LOCK_WINDOW_FOCUS);
    mouse(HAIKU_MOUSE_DOWN, point);
  }
  void MouseUp(BPoint point) { mouse(HAIKU_MOUSE_UP, point); }
  void MouseMoved(BPoint point, uint32, const BMessage *)
  { mouse(HAIKU_MOUSE_MOVED, point); }
  void KeyDown(const char *bytes, int32 length) { key(HAIKU_KEY_DOWN, bytes, length); }
  void KeyUp(const char *bytes, int32 length) { key(HAIKU_KEY_UP, bytes, length); }
  void MessageReceived(BMessage *message)
  {
    if (message->what == B_MOUSE_WHEEL_CHANGED)
      {
        HAIKUEvent e = owner->event(HAIKU_SCROLL);
        float x = 0, y = 0;
        BPoint point;
        uint32 buttons;
        GetMouse(&point, &buttons, false);
        message->FindFloat("be:wheel_delta_x", &x);
        message->FindFloat("be:wheel_delta_y", &y);
        e.x = point.x; e.y = Bounds().Height() - point.y;
        e.deltaX = -x; e.deltaY = -y;
        owner->send(e);
      }
    else
      BView::MessageReceived(message);
  }
};

HAIKUWindow::HAIKUWindow(HAIKUDisplay *d, int n, BRect frame)
  : BWindow(frame, "GNUstep", B_NO_BORDER_WINDOW_LOOK, B_NORMAL_WINDOW_FEEL,
      B_NOT_ZOOMABLE | B_NOT_MINIMIZABLE | B_NOT_RESIZABLE | B_WILL_ACCEPT_FIRST_CLICK),
    display(d), number(n), bitmap(NULL), shown(false), requestedActivation(false)
{
  content = new HaikuView(this);
  AddChild(content);
  content->MakeFocus(true);
}

extern "C" {
HAIKUDisplay *HAIKUOpenDisplay(void)
{
  HAIKUDisplay *display = new HAIKUDisplay;
  display->application = NULL;
  display->thread = -1;
  display->ownsApplication = be_app == NULL;
  image_info image;
  int32 cookie = 0;
  uint32 hash = 2166136261U;
  while (get_next_image_info(B_CURRENT_TEAM, &cookie, &image) == B_OK)
    if (image.type == B_APP_IMAGE)
      {
        for (const unsigned char *p = reinterpret_cast<const unsigned char *>(image.name); *p; ++p)
          hash = (hash ^ *p) * 16777619U;
        break;
      }
  snprintf(display->signature, sizeof(display->signature),
    "application/x-vnd.GNUstep-%08x", static_cast<unsigned>(hash));
  if (display->queue.descriptor() < 0)
    { delete display; return NULL; }
  if (display->ownsApplication)
    {
      display->ready = create_sem(0, "GNUstep application ready");
      if (display->ready < 0)
        { HAIKUCloseDisplay(display); return NULL; }
      display->thread = spawn_thread(applicationThread, "GNUstep Haiku application",
        B_NORMAL_PRIORITY, display);
      if (display->thread < 0 || resume_thread(display->thread) != B_OK)
        {
          if (display->thread >= 0) kill_thread(display->thread);
          display->thread = -1;
          delete_sem(display->ready);
          HAIKUCloseDisplay(display);
          return NULL;
        }
      status_t result;
      do { result = acquire_sem(display->ready); } while (result == B_INTERRUPTED);
      delete_sem(display->ready);
      if (display->status != B_OK)
        {
          wait_for_thread(display->thread, &result);
          display->thread = -1;
          display->application = NULL;
          HAIKUCloseDisplay(display);
          return NULL;
        }
    }
  else
    display->application = be_app;
  return display;
}

void HAIKUCloseDisplay(HAIKUDisplay *display)
{
  if (display == NULL) return;
  // The server must destroy all windows before closing their shared queue.
  if (display->ownsApplication && display->thread >= 0)
    {
      status_t result;
      BMessenger(display->application).SendMessage('gsqt');
      wait_for_thread(display->thread, &result);
    }
  delete display;
}
int HAIKUEventDescriptor(HAIKUDisplay *display) { return display->queue.descriptor(); }
int HAIKUNextEvent(HAIKUDisplay *display, HAIKUEvent *event)
{ return display->queue.pop(event); }
void HAIKUScreenBounds(double *x, double *y, double *width, double *height)
{
  BRect frame = BScreen().Frame();
  *x = frame.left; *y = frame.top;
  *width = frame.Width() + 1; *height = frame.Height() + 1;
}
HAIKUWindow *HAIKUCreateWindow(HAIKUDisplay *display, int number,
  double x, double y, double width, double height)
{
  if (width < 1 || height < 1) return NULL;
  HAIKUWindow *window = new HAIKUWindow(display, number,
    BRect(x, y, x + width - 1, y + height - 1));
  // Start the looper while hidden. Run consumes the construction lock,
  // so subsequent Show calls do not unexpectedly consume our caller lock.
  if (window->Run() < B_OK)
    { HAIKUDestroyWindow(window); return NULL; }
  return window;
}
void HAIKUDestroyWindow(HAIKUWindow *window)
{ if (window != NULL && window->Lock()) window->Quit(); }
void HAIKUOrderWindow(HAIKUWindow *window, int order, HAIKUWindow *relative)
{
  if (!window->Lock()) return;
  if (order == HAIKU_WINDOW_OUT)
    { if (window->shown) { window->Hide(); window->shown = false; } }
  else
    {
      if (!window->shown) { window->Show(); window->shown = true; }
      window->Minimize(false);
      if (order == HAIKU_WINDOW_BELOW) window->SendBehind(relative);
      else window->activateFromAppKit();
    }
  window->Unlock();
}
void HAIKUSetStyle(HAIKUWindow *window, unsigned style)
{
  if (!window->Lock()) return;
  window->SetLook((style & 1) ? B_TITLED_WINDOW_LOOK : B_NO_BORDER_WINDOW_LOOK);
  uint32 flags = window->Flags();
  flags &= ~(B_NOT_CLOSABLE | B_NOT_MINIMIZABLE | B_NOT_RESIZABLE | B_NOT_ZOOMABLE);
  if (!(style & 2)) flags |= B_NOT_CLOSABLE;
  if (!(style & 4)) flags |= B_NOT_MINIMIZABLE;
  if (!(style & 8)) flags |= B_NOT_RESIZABLE | B_NOT_ZOOMABLE;
  window->SetFlags(flags);
  window->Unlock();
}
void HAIKUSetTitle(HAIKUWindow *window, const char *title)
{ if (window->Lock()) { window->SetTitle(title); window->Unlock(); } }
void HAIKUSetFrame(HAIKUWindow *window, double x, double y, double width, double height)
{
  if (window->Lock())
    {
      window->MoveTo(x, y);
      window->ResizeTo(std::max(1.0, width) - 1, std::max(1.0, height) - 1);
      window->Unlock();
    }
}
void HAIKUGetFrame(HAIKUWindow *window, double *x, double *y, double *w, double *h)
{
  *x = *y = 0; *w = *h = 1;
  if (window->Lock())
    {
      BRect frame = window->Frame();
      *x = frame.left; *y = frame.top;
      *w = frame.Width() + 1; *h = frame.Height() + 1;
      window->Unlock();
    }
}
int HAIKUWindowIsActive(HAIKUWindow *window)
{
  if (!window->Lock()) return 0;
  bool active = window->IsActive();
  window->Unlock();
  return active;
}
void HAIKUActivateWindow(HAIKUWindow *window)
{ if (window->Lock()) { window->activateFromAppKit(); window->Unlock(); } }
void HAIKUMiniaturizeWindow(HAIKUWindow *window)
{ if (window->Lock()) { window->Minimize(true); window->Unlock(); } }
void HAIKUSetSizeLimits(HAIKUWindow *window, double minW, double minH, double maxW, double maxH)
{
  if (window->Lock())
    {
      window->SetSizeLimits(minW - 1, maxW - 1, minH - 1, maxH - 1);
      window->Unlock();
    }
}
int HAIKUPresent(HAIKUWindow *window, const unsigned char *pixels,
  int width, int height, int stride)
{
  if (width <= 0 || height <= 0 || width > INT32_MAX / 4
      || stride < width * 4 || !window->Lock()) return 0;
  BBitmap *bitmap = window->bitmap;
  if (bitmap == NULL || bitmap->Bounds().IntegerWidth() + 1 != width
      || bitmap->Bounds().IntegerHeight() + 1 != height)
    {
      bitmap = new BBitmap(BRect(0, 0, width - 1, height - 1), B_RGB32);
      if (bitmap->InitCheck() != B_OK)
        { delete bitmap; window->Unlock(); return 0; }
      delete window->bitmap;
      window->bitmap = bitmap;
    }
  unsigned char *destination = static_cast<unsigned char *>(bitmap->Bits());
  for (int y = 0; y < height; ++y)
    {
      const uint32_t *source = reinterpret_cast<const uint32_t *>(pixels + static_cast<size_t>(y) * stride);
      unsigned char *row = destination + static_cast<size_t>(y) * bitmap->BytesPerRow();
      for (int x = 0; x < width; ++x)
        {
          // Cairo RGB24/ARGB32 uses native-endian RRGGBB; B_RGB32 is B,G,R,X.
          row[4*x] = source[x] & 255;
          row[4*x+1] = (source[x] >> 8) & 255;
          row[4*x+2] = (source[x] >> 16) & 255;
          row[4*x+3] = 255;
        }
    }
  window->content->Invalidate();
  window->Unlock();
  return 1;
}
void HAIKUMouseLocation(double *x, double *y)
{
  BPoint point;
  uint32 buttons;
  get_mouse(&point, &buttons);
  *x = point.x; *y = point.y;
}
void HAIKUSetLevel(HAIKUWindow *window, int floating, int avoidsFocus)
{
  if (window->Lock())
    {
      window->SetFeel(floating ? B_FLOATING_APP_WINDOW_FEEL : B_NORMAL_WINDOW_FEEL);
      uint32 flags = window->Flags();
      window->SetFlags(avoidsFocus ? flags | B_AVOID_FOCUS : flags & ~B_AVOID_FOCUS);
      window->Unlock();
    }
}
void HAIKUBeep(void) { beep(); }
void HAIKUSetCursor(int textCursor)
{
  BCursor cursor(textCursor ? B_CURSOR_ID_I_BEAM : B_CURSOR_ID_SYSTEM_DEFAULT);
  be_app->SetCursor(&cursor);
}
void HAIKUHideCursor(int hidden)
{ if (hidden) be_app->HideCursor(); else be_app->ShowCursor(); }
}
