// Process groups: `qa/up.sh`, and Appium, each started in a group of its own,
// so it and everything it starts are stopped together. moonbitlang/async
// starts a child in the caller's group, so this is done here. Windows has no
// such groups: there `trot_spawn_group` starts nothing and answers 0, which
// the caller turns into a refusal, and the rest answer as for a group that
// has ended.
#include <errno.h>
#include <stdint.h>

#include "moonbit.h"

#ifdef _WIN32
#include <process.h>

int32_t trot_spawn_group(moonbit_bytes_t dir, moonbit_bytes_t command,
                         moonbit_bytes_t log) {
  (void)dir;
  (void)command;
  (void)log;
  return 0;
}

int32_t trot_kill_group(int32_t pgid, int32_t sig) {
  (void)pgid;
  (void)sig;
  return ESRCH;
}

int32_t trot_reap(int32_t pid) {
  (void)pid;
  return 1;
}

int32_t trot_pid(void) { return (int32_t)_getpid(); }

#else
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

// Runs the shell's `command` in `dir`, in a new process group led by it, its
// stdin /dev/null and its stdout and stderr the file `log`. Each argument
// is a NUL-terminated string. Answers the pid, which is the group's id, or
// a negative errno.
int32_t trot_spawn_group(moonbit_bytes_t dir, moonbit_bytes_t command,
                         moonbit_bytes_t log) {
  posix_spawn_file_actions_t actions;
  posix_spawnattr_t attr;
  posix_spawn_file_actions_init(&actions);
  posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0);
  posix_spawn_file_actions_addopen(&actions, 1, (const char *)log,
                                   O_WRONLY | O_CREAT | O_TRUNC, 0644);
  posix_spawn_file_actions_adddup2(&actions, 1, 2);
  posix_spawnattr_init(&attr);
  // The runtime may block signals it waits on; the product must not inherit
  // that mask, or it could not be stopped.
  sigset_t none, defaults;
  sigemptyset(&none);
  sigemptyset(&defaults);
  sigaddset(&defaults, SIGINT);
  sigaddset(&defaults, SIGTERM);
  sigaddset(&defaults, SIGHUP);
  sigaddset(&defaults, SIGPIPE);
  sigaddset(&defaults, SIGCHLD);
  posix_spawnattr_setsigmask(&attr, &none);
  posix_spawnattr_setsigdefault(&attr, &defaults);
  posix_spawnattr_setpgroup(&attr, 0);
  short flags = POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK |
                POSIX_SPAWN_SETSIGDEF;
#ifdef POSIX_SPAWN_CLOEXEC_DEFAULT
  // Only the three descriptors above: none of the tool's own.
  flags |= POSIX_SPAWN_CLOEXEC_DEFAULT;
#endif
  posix_spawnattr_setflags(&attr, flags);
  char *argv[] = {"/bin/sh", "-c", "cd \"$0\" && eval \"$1\"",
                  (char *)dir, (char *)command, NULL};
  pid_t pid = 0;
  int err = posix_spawn(&pid, "/bin/sh", &actions, &attr, argv, environ);
  posix_spawn_file_actions_destroy(&actions);
  posix_spawnattr_destroy(&attr);
  return err == 0 ? (int32_t)pid : -err;
}

// Sends `sig` to every process of the group `pgid`; 0 checks it has one.
// Answers 0, or the errno (ESRCH: the group is empty).
int32_t trot_kill_group(int32_t pgid, int32_t sig) {
  return kill(-(pid_t)pgid, sig) == 0 ? 0 : errno;
}

// Reaps the group's leader if it has ended: 1 when it has (or is not this
// process's child), 0 while it runs.
int32_t trot_reap(int32_t pid) {
  int status;
  pid_t got = waitpid((pid_t)pid, &status, WNOHANG);
  return (got == (pid_t)pid || (got < 0 && errno == ECHILD)) ? 1 : 0;
}

// This process's id.
int32_t trot_pid(void) { return (int32_t)getpid(); }
#endif
