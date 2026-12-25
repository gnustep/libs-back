# Experimental Haiku back end

This back end pairs a native Haiku window server with GNUstep's existing
Cairo/FreeType/Fontconfig renderer. It has been built and exercised on Haiku,
but remains experimental with the feature limitations listed below. It does
not require X11.

## Build on Haiku

Install and configure compatible GNUstep Make, Base and GUI first, including
an Objective-C runtime. Install the development headers and libraries for
Cairo (with FreeType support), FreeType and Fontconfig, plus a C++11 compiler
and Haiku's development kit. The C++ compiler must target the same ABI as libbe;
start with Haiku x86_64 rather than the GCC 2 hybrid ABI.

From the libs-back root, in a shell configured for GNUstep:

```sh
autoconf
./configure --enable-server=haiku --enable-graphics=cairo --with-name=haiku
make
make install
```

Use the main `~/Development/gnustep/libs-back` checkout for both builds and
validation. In a new Haiku Terminal, load the installed GNUstep environment
before configuring or running make:

```sh
cd ~/Development/gnustep/libs-back
. ~/GNUstep/System/Library/Makefiles/GNUstep.sh
pkg-config --modversion cairo cairo-ft freetype2 fontconfig
```

Adjust the environment path to your installation. If development packages are
staged in an SDK, add its `develop/lib/pkgconfig` directory to `PKG_CONFIG_PATH`
before configuring. A runtime package alone may not provide headers, linker
symlinks or `.pc` files. Use development files compatible with the installed
libraries and Haiku release; packages for a newer Haiku release may not work.
Keep machine-specific SDK paths in the shell environment, not in source files.

The Haiku target defaults to `server=haiku` and `graphics=cairo`. Configuration
rejects other graphics implementations and missing Haiku/Cairo/font dependencies.
Use a named back end to keep the experimental bundle alongside another back end.
Select it with GNUstep's `GSBackend` default (for example, pass
`-GSBackend libgnustep-haiku` to the test application).

## Architecture

* `HaikuServer.m` implements `GSDisplayServer`. It owns window-number/device
  mappings and translates bridge records into GNUstep events. It registers a
  pipe with the GNUstep run loop in default, reply, modal and tracking modes.
* `HaikuBridge.cpp` confines Haiku C++ APIs to one translation unit. If no
  `BApplication` exists, it constructs and runs one on a dedicated thread;
  It waits for the native application's `ReadyToRun` callback before publishing
  the display. An existing application is borrowed and never stopped by this back end.
  Each native window looper runs while hidden before the window is shown.
* Native callbacks enqueue plain C records. They never invoke AppKit. The
  queue mutex protects both event records and the empty/nonempty wake-byte
  transition. Consecutive motion events for the same window/button state
  are coalesced; key and button transitions retain their order.
* `HaikuCairoSurface.m` renders into a Cairo ARGB32 image so that hidden windows
  used for `NSImage` drawing preserve alpha. Native windows remain opaque. Flushing
  copies a complete frame into a native `BBitmap`, accounting for both strides
  and explicitly translating native-endian Cairo words into Haiku BGRX bytes.
  Both bitmap replacement/copying and native drawing hold the window lock.
  `BView::Draw` presents the saved bitmap on exposure without asking AppKit
  to draw from a native thread.
* GNUstep owns decorations inside borderless native windows. Frame conversions
  invert the vertical axis; Haiku's inclusive rectangle endpoints use width
  and height minus one. AppKit resize handling recreates the drawing device.
* Device records outlive their native windows if saved graphics states still
  reference them. Closing a native window nulls its handle before removing the
  server's reference. Late callbacks for removed window numbers are discarded.
* Shutdown unregisters run-loop sources, synchronously destroys native windows,
  stops and joins an owned native application, then destroys the event queue.

Native close requests are queued and return false to Haiku; AppKit decides
whether closing is allowed. Window-order constants are translated explicitly
between AppKit and the bridge. Geometry callbacks read the current native frame
and acknowledge it to the GNUstep window on the application thread, avoiding
stale snapshots and ensuring AppKit's frame stays synchronized.

## Current coverage and limitations

Implemented: screen bounds/depth, window creation/destruction, show/hide,
movement/resizing, focus, titles, size limits, basic normal/floating levels,
buffered presentation/exposure, mouse buttons/drags/wheel, UTF-8 keyboard input,
navigation/function keys, modifiers, arrow/I-beam cursors, in-process drag and
drop (including palette-to-document drops), and system beep.
All backing-store modes currently use a buffer. Levels are approximated with
Haiku normal/floating application feels; exact relative ordering and native
child-window relationships need further work.

Not implemented: native Haiku decoration metrics, custom image/recolored
cursors (fall back to the arrow), transparent windows, native clipboard
interoperability, external drag and drop, input-method composition, native
file-open/application activation integration, multiple-display-server ownership,
per-display scaling, explicit pointer warping/capture and OpenGL. Mouse-down
tracking uses Haiku's native pointer event mask. The screen implementation
currently exposes Haiku's default screen only. Resize increments and document
edited markers are ignored.

## Validation

From the configured main checkout, run `make -C Tests/haiku check-native`, then
`make check` after installation. Build and launch `Tests/haiku/HaikuSmoke.app`
from the same checkout for interactive checks.

Validated on Haiku x86_64 hrev57937+129 with Clang 20.1.8. The installed backend
passed 242 backend-suite tests, with 44 sets skipped for other configurations.
Native bridge startup/shutdown checks passed five consecutive runs, and the
bitmap-context test passed ten consecutive standalone runs. The smoke application
was checked for rendering, button and keyboard input, movement, programmatic
resizing, rejected close requests and clean termination. See
[the Haiku test notes](../../Tests/haiku/README.md) for commands and limitations.

A portable queue regression test runs without Haiku:

```sh
c++ -std=c++11 -Wall -Wextra -Werror -pthread -IHeaders \
  Tests/haiku/event-queue.cpp -o /tmp/haiku-event-queue
/tmp/haiku-event-queue
```

On Haiku, after installing the back end, build the manual application:

```sh
cd Tests/haiku
make
./HaikuSmoke.app/HaikuSmoke -GSBackend libgnustep-haiku
```

Check the button counter, text editing (including UTF-8, navigation, selection
and modifier keys), dragging/resizing the window, repaint after covering it,
focus changes, minimization/restoration and closing. The first close must be
rejected without destroying the native window; the second should exit. Also
exercise menus and modal panels in a larger GNUstep application, repeatedly
resize/close/reopen windows, and check for stale callbacks or deadlocks before
considering this back end usable.
