/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 * Portable regression test: no Haiku installation required.
 */
#include "../../Source/haiku/HaikuEventQueue.h"
#include <assert.h>
#include <poll.h>

static const int count = 50000;
static void *produce(void *argument)
{
  HaikuEventQueue *queue = static_cast<HaikuEventQueue *>(argument);
  for (int i = 0; i < count; ++i)
    {
      HAIKUEvent event = {};
      event.type = HAIKU_KEY_DOWN;
      event.key = i;
      queue->push(event);
    }
  return NULL;
}
static bool readable(int descriptor, int timeout)
{
  struct pollfd fd = { descriptor, POLLIN, 0 };
  return poll(&fd, 1, timeout) == 1 && (fd.revents & POLLIN);
}
int main()
{
  HaikuEventQueue queue;
  assert(queue.descriptor() >= 0);
  assert(!readable(queue.descriptor(), 0));
  HAIKUEvent event = {};
  event.type = HAIKU_MOUSE_MOVED; event.window = 1;
  queue.push(event);
  event.x = 42; queue.push(event);
  assert(readable(queue.descriptor(), 0));
  assert(queue.pop(&event) && event.x == 42);
  assert(!queue.pop(&event));
  assert(!readable(queue.descriptor(), 0));
  pthread_t producer;
  assert(pthread_create(&producer, NULL, produce, &queue) == 0);
  for (int i = 0; i < count; ++i)
    {
      assert(readable(queue.descriptor(), 5000));
      assert(queue.pop(&event));
      assert(event.type == HAIKU_KEY_DOWN && event.key == i);
    }
  assert(pthread_join(producer, NULL) == 0);
  assert(!readable(queue.descriptor(), 0));
  assert(!queue.pop(&event));
  return 0;
}
