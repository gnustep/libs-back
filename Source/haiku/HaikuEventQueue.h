/* Copyright (C) 2026 Free Software Foundation, Inc.
 * Distributed under the GNU LGPL, version 2 or later; see COPYING.LIB.
 */
#ifndef GS_HAIKU_EVENT_QUEUE_H
#define GS_HAIKU_EVENT_QUEUE_H
#include "haiku/HaikuBridge.h"
#include <deque>
#include <pthread.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

/* A single wake byte represents a nonempty queue. Both the transition and
 * draining that byte occur under the same mutex, preventing lost wakeups.
 * Callers must stop producers before destroying the queue.
 */
class HaikuEventQueue {
  int descriptors[2];
  pthread_mutex_t lock;
  std::deque<HAIKUEvent> events;
  HaikuEventQueue(const HaikuEventQueue &);
  HaikuEventQueue &operator=(const HaikuEventQueue &);
public:
  HaikuEventQueue()
  {
    descriptors[0] = descriptors[1] = -1;
    pthread_mutex_init(&lock, NULL);
    if (pipe(descriptors) == 0)
      {
        bool valid = true;
        for (int i = 0; i < 2; ++i)
          valid = valid && fcntl(descriptors[i], F_SETFL, O_NONBLOCK) != -1
            && fcntl(descriptors[i], F_SETFD, FD_CLOEXEC) != -1;
        if (!valid)
          {
            close(descriptors[0]); close(descriptors[1]);
            descriptors[0] = descriptors[1] = -1;
          }
      }
  }
  ~HaikuEventQueue()
  {
    if (descriptors[0] >= 0) close(descriptors[0]);
    if (descriptors[1] >= 0) close(descriptors[1]);
    pthread_mutex_destroy(&lock);
  }
  int descriptor() const { return descriptors[0]; }
  void push(const HAIKUEvent &event)
  {
    pthread_mutex_lock(&lock);
    bool wake = events.empty();
    if (!wake && event.type == HAIKU_MOUSE_MOVED
        && events.back().type == HAIKU_MOUSE_MOVED
        && events.back().window == event.window
        && events.back().buttons == event.buttons)
      events.back() = event;
    else
      events.push_back(event);
    if (wake)
      {
        char byte = 1;
        ssize_t result;
        do { result = write(descriptors[1], &byte, 1); }
        while (result < 0 && errno == EINTR);
      }
    pthread_mutex_unlock(&lock);
  }
  bool pop(HAIKUEvent *event)
  {
    pthread_mutex_lock(&lock);
    bool available = !events.empty();
    if (available)
      {
        *event = events.front();
        events.pop_front();
        if (events.empty())
          {
            char byte;
            ssize_t result;
            do { result = read(descriptors[0], &byte, 1); }
            while (result < 0 && errno == EINTR);
          }
      }
    pthread_mutex_unlock(&lock);
    return available;
  }
};
#endif
