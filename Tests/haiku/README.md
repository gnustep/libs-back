# Haiku backend

The Haiku server uses Interface Kit windows and input events with Cairo image
surfaces for drawing. GNUstep draws its window decorations. It requires GNUstep
Make with Haiku shared-library and bundle support, GNUstep Base with XML support,
and an installed GNUstep GUI library.

Install the development packages for Cairo, FreeType and Fontconfig, then build
from the repository root in a Haiku Terminal:

```sh
pkgman install cairo_devel freetype_devel fontconfig_devel
. ~/GNUstep/System/Library/Makefiles/GNUstep.sh
./configure --enable-server=haiku --enable-graphics=cairo
make
make install
```

Adjust the GNUstep environment path and installation domain for your setup. A
running Haiku `app_server` is required for the native tests and applications.
If development files are staged outside the system prefix, prepend their
`pkgconfig` directory to `PKG_CONFIG_PATH` before configuring.

## Regression tests

Run the standalone checks from this checkout (no separate test tree is needed):

```sh
cd ~/Development/gnustep/libs-back
. ~/GNUstep/System/Library/Makefiles/GNUstep.sh
make -C Tests/haiku check-native
```

The command checks the queue and, on Haiku with a running `app_server`, native
window creation, ordering, geometry and teardown. Temporary executables are
built under `Tests/haiku/obj` and removed afterward. On other POSIX systems,
the queue check runs and the native bridge check is skipped.

From the repository root, the queue test also runs on other POSIX systems:

```sh
clang++ -std=c++11 -pthread -IHeaders Tests/haiku/event-queue.cpp -o /tmp/haiku-queue
/tmp/haiku-queue
```

On Haiku, check native window creation, ordering, geometry and teardown:

```sh
clang++ -std=c++11 -pthread -IHeaders -ISource/haiku \
  Tests/haiku/native-bridge.cpp Source/haiku/HaikuBridge.cpp \
  -lbe -o /tmp/haiku-native-bridge
/tmp/haiku-native-bridge
```

After installing the backend, `make check` runs the backend suite, including
font selection and queued Haiku geometry tests. The geometry test checks that
rapid programmatic moves and resizes do not roll AppKit's frame back to an
earlier native callback.

## Interactive smoke test

```sh
cd Tests/haiku
make
./HaikuSmoke.app/HaikuSmoke -GSBackend libgnustep-back
```

Check that the text and controls render, the button updates its counter, text
can be selected and edited, and dragging and resizing preserve the window's
position and contents. The resize button also exercises programmatic resizing
and control layout. The first close request is intentionally rejected; the
second should terminate the application. Progress is logged to standard error.
The backend argument selects this backend for the test without changing the
user's global defaults.

Native windows are currently opaque. The pasteboard serves GNUstep applications
only; it does not bridge Haiku's native clipboard. Custom image cursors, native child-window parenting,
and OpenGL contexts are not implemented.

### Overlapping-window focus regression

After installing the backend, run
`make -C Tests/haiku all GNUSTEP_INSTALLATION_DOMAIN=SYSTEM` and then
`Tests/haiku/HaikuFocusCheck.app/HaikuFocusCheck` from the repository root.
The check alternates two overlapping windows 40 times, allows native callbacks
to drain for three seconds, and fails if stale activation callbacks produce
additional key-window notifications. Repeat with
`-GSBackHandlesWindowDecorations NO` to cover GNUstep decorations.
