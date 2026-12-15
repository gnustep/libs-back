/* SIGTERM and SIGINT make the application terminate through -terminate:.
 *
 * The signal may arrive while the main thread is anywhere, for instance
 * inside malloc(), and on any thread of the process.  -terminate: posts
 * notifications, sends Objective-C messages and allocates memory, none of
 * which is async-signal-safe, so it must not run in the signal handler: an
 * application interrupted inside malloc() then deadlocks on the allocator's
 * lock and never exits.  These checks send the signal while the main thread
 * is busy allocating and expect -terminate: to run afterwards, once, on the
 * main thread, from the run loop - also inside a modal session.
 *
 * Each case runs in a child process, so that the termination is observed
 * from outside and a hang is caught by a timeout instead of hanging the
 * test.
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include "config.h"

#if defined(BUILD_SERVER) && defined(SERVER_x11) && BUILD_SERVER == SERVER_x11

#import <AppKit/AppKit.h>

#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>

/* What the child reports through its pipe when -terminate: has run. */
#define REPORT_RUN_LOOP   'M'   /* main thread, after the busy period */
#define REPORT_IN_SIGNAL  'S'   /* main thread, inside the busy period */
#define REPORT_OTHER      'T'   /* on a thread other than the main one */
#define REPORT_REENTERED  'R'   /* entered again before it had finished */
#define CHILD_NO_DISPLAY  77
#define EXPECTED          @"M"

typedef enum
{
  CaseMainThread,
  CaseOtherThread,
  CaseTwice,
  CaseModal
} SignalCase;

static int		reportFd = -1;
static SignalCase	signalCase;
static volatile int	busy = 0;
static int		willTerminateCount = 0;
static pthread_t	mainThread;
static pthread_t	sleeper;

static void *
sleepForever(void *arg)
{
  for (;;)
    {
      pause();
    }
  return NULL;
}

/* Keeps the allocator busy for a while, so the signal is likely to land
 * inside malloc() or free() as in an application doing real work. */
static void
allocateFor(NSTimeInterval seconds)
{
  NSDate	*end = [NSDate dateWithTimeIntervalSinceNow: seconds];

  while ([end timeIntervalSinceNow] > 0)
    {
      unsigned	i;

      for (i = 0; i < 1000; i++)
	{
	  free(malloc(16 + (i % 512)));
	}
    }
}

static void
report(char c)
{
  ssize_t	n;

  do
    {
      n = write(reportFd, &c, 1);
    }
  while (n < 0 && EINTR == errno);
}

@interface Probe : NSObject
@end

@implementation Probe

- (void) willTerminate: (NSNotification*)n
{
  willTerminateCount++;
  if (willTerminateCount > 1)
    {
      report(REPORT_REENTERED);
      return;
    }
  if (!pthread_equal(pthread_self(), mainThread))
    {
      report(REPORT_OTHER);
    }
  else if (busy)
    {
      report(REPORT_IN_SIGNAL);
    }
  else
    {
      report(REPORT_RUN_LOOP);
    }

  if (CaseTwice == signalCase)
    {
      /* A second signal while the first termination is still under way
       * must not start another one, even when the run loop runs again. */
      pthread_kill(mainThread, SIGTERM);
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
			      beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
      [[NSRunLoop currentRunLoop] runMode: NSModalPanelRunLoopMode
			      beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
    }
}

- (void) busyWithSignal: (id)unused
{
  busy = 1;
  if (CaseOtherThread == signalCase)
    {
      pthread_kill(sleeper, SIGTERM);
    }
  else
    {
      pthread_kill(mainThread, SIGTERM);
    }
  allocateFor(0.3);
  busy = 0;
}

- (void) runModal: (id)unused
{
  NSPanel	*panel;

  panel = [[NSPanel alloc] initWithContentRect: NSMakeRect(100, 100, 200, 100)
				     styleMask: NSTitledWindowMask
				       backing: NSBackingStoreBuffered
					 defer: NO];
  [self performSelector: @selector(busyWithSignal:)
	     withObject: nil
	     afterDelay: 0.1
		inModes: [NSArray arrayWithObject: NSModalPanelRunLoopMode]];
  [NSApp runModalForWindow: panel];
  /* Only reached when the modal session ended without terminating. */
  exit(3);
}

@end

static void
runChild(SignalCase c)
{
  Probe	*probe;

  signalCase = c;
  mainThread = pthread_self();
  if (pthread_create(&sleeper, NULL, sleepForever, NULL) != 0)
    {
      exit(4);
    }

  NS_DURING
    {
      [NSApplication sharedApplication];
    }
  NS_HANDLER
    {
      exit(CHILD_NO_DISPLAY);
    }
  NS_ENDHANDLER

  probe = [Probe new];
  [[NSNotificationCenter defaultCenter]
    addObserver: probe
       selector: @selector(willTerminate:)
	   name: NSApplicationWillTerminateNotification
	 object: nil];

  if (CaseModal == c)
    {
      [probe performSelector: @selector(runModal:)
		  withObject: nil
		  afterDelay: 0.1];
    }
  else
    {
      [probe performSelector: @selector(busyWithSignal:)
		  withObject: nil
		  afterDelay: 0.1];
    }
  [NSApp run];
  /* -terminate: exits; returning from -run means it never ran. */
  exit(2);
}

/* Runs one case in a child and returns everything it reported, one
 * character per -terminate: notification.  *status gets the exit status,
 * or -1 when the child had to be killed after the timeout. */
static NSString *
runCase(SignalCase c, int *status)
{
  int		fds[2];
  pid_t		pid;
  char		buf[16];
  ssize_t	n;
  NSDate	*deadline;

  *status = -1;
  if (pipe(fds) != 0)
    {
      return @"";
    }
  pid = fork();
  if (0 == pid)
    {
      NSAutoreleasePool	*pool = [NSAutoreleasePool new];

      close(fds[0]);
      reportFd = fds[1];
      runChild(c);
      [pool release];
      exit(5);
    }
  close(fds[1]);
  if (pid < 0)
    {
      close(fds[0]);
      return @"";
    }

  deadline = [NSDate dateWithTimeIntervalSinceNow: 10.0];
  for (;;)
    {
      int	st;
      pid_t	r = waitpid(pid, &st, WNOHANG);

      if (r == pid)
	{
	  *status = st;
	  break;
	}
      if ([deadline timeIntervalSinceNow] < 0)
	{
	  kill(pid, SIGKILL);
	  waitpid(pid, &st, 0);
	  break;
	}
      usleep(20000);
    }
  n = read(fds[0], buf, sizeof(buf));
  close(fds[0]);
  if (n <= 0)
    {
      return @"";
    }
  return [[[NSString alloc] initWithBytes: buf
				   length: n
				 encoding: NSASCIIStringEncoding] autorelease];
}

static BOOL
exitedCleanly(int status)
{
  return status >= 0 && WIFEXITED(status) && 0 == WEXITSTATUS(status);
}

int
main(void)
{
  NSAutoreleasePool	*arp = [NSAutoreleasePool new];
  int			status;
  NSString		*r;

  START_SET("termination signal")

  r = runCase(CaseMainThread, &status);
  if (status >= 0 && WIFEXITED(status)
    && CHILD_NO_DISPLAY == WEXITSTATUS(status))
    {
      SKIP("no display server available")
    }

  PASS(exitedCleanly(status),
    "SIGTERM while the main thread allocates terminates the application")
  PASS([r isEqual: EXPECTED],
    "-terminate: runs from the run loop, not inside the signal handler"
    " (reported \"%s\")", [r UTF8String])

  r = runCase(CaseOtherThread, &status);
  PASS(exitedCleanly(status),
    "SIGTERM delivered to another thread terminates the application")
  PASS([r isEqual: EXPECTED],
    "-terminate: runs on the main thread when another thread got the"
    " signal (reported \"%s\")", [r UTF8String])

  r = runCase(CaseTwice, &status);
  PASS(exitedCleanly(status),
    "a second SIGTERM during termination does not prevent the exit")
  PASS([r isEqual: EXPECTED],
    "a second SIGTERM during termination does not run -terminate: again"
    " (reported \"%s\")", [r UTF8String])

  r = runCase(CaseModal, &status);
  PASS(exitedCleanly(status),
    "SIGTERM during a modal session terminates the application")
  PASS([r isEqual: EXPECTED],
    "-terminate: runs from the modal session's run loop"
    " (reported \"%s\")", [r UTF8String])

  END_SET("termination signal")

  [arp release];
  return 0;
}

#else

int
main(void)
{
  START_SET("termination signal")
    SKIP("back is not built with the x11 display server")
  END_SET("termination signal")
  return 0;
}

#endif
