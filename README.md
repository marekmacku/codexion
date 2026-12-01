*This project has been created as part of the 42 curriculum by mmacku.*

## Description

Codexion is a concurrency simulation written in C with POSIX threads. `number_of_coders` coders sit
in a ring around a shared Quantum Compiler, with one USB dongle between each pair of neighbours
(so there are as many dongles as coders). A coder loops through three phases: **compile** (holding
its left and right dongles), **debug**, and **refactor**. After a dongle is released it stays
unavailable for `dongle_cooldown` ms. A coder that hasn't *started* a compile within
`time_to_burnout` ms of its previous compile start (or of the simulation start) **burns out**, which
ends the simulation. The simulation also ends once every coder has compiled at least
`number_of_compiles_required` times.

When several coders want the same dongles, an arbiter decides who gets them according to the
`scheduler` argument:

- `fifo`: requests are served in arrival order.
- `edf` (Earliest Deadline First): the coder with the earliest burnout deadline
  (`last_compile_start + time_to_burnout`) is served first.

Overview of the implementation:

- One thread per coder, plus one monitor thread.
- All pending requests live in one binary min-heap (written from scratch). The heap key is the
  arrival ticket (`fifo`) or the deadline (`edf`).
- A coder gets **both** of its dongles in one step, or neither.
- The monitor detects burnout, detects completion, and re-runs the arbiter every 0.5 ms so that
  dongles whose cooldown just ended are handed out.

## Instructions

### Build

```sh
make        # builds ./codexion with cc -Wall -Wextra -Werror -pthread
make clean  # removes object files
make fclean # removes object files and the binary
make re     # fclean + all
```

### Run

```sh
./codexion number_of_coders time_to_burnout time_to_compile time_to_debug \
           time_to_refactor number_of_compiles_required dongle_cooldown scheduler
```

All 8 arguments are mandatory. Times are in milliseconds.

- Every number must be a plain non-negative integer made of digits only (no sign, no spaces, no
  decimals) and at most 2147483647.
- `number_of_coders` must be at least 1.
- `scheduler` must be exactly `fifo` or `edf`.
- Invalid input prints `Error: invalid arguments` on stderr and exits with status 1.
- `number_of_compiles_required = 0` means every coder has already compiled 0 times, so the
  program exits immediately with no output.

Output format, one line per state change:

```
timestamp_in_ms X has taken a dongle
timestamp_in_ms X is compiling
timestamp_in_ms X is debugging
timestamp_in_ms X is refactoring
timestamp_in_ms X burned out
```

### Examples

| Command | Expected behaviour |
|---|---|
| `./codexion 1 800 200 200 200 10 0 fifo` | One dongle, never two: `800 1 burned out` |
| `./codexion 5 2000 200 200 200 10 0 fifo` | No burnout, stops after 10 compiles each |
| `./codexion 5 2000 200 200 200 7 0 edf` | No burnout, stops after 7 compiles each |
| `./codexion 5 500 200 200 200 10 0 fifo` | Infeasible (cycle 600 > 500): burnout at ≈500, last line |
| `./codexion 5 3000 200 200 200 10 400 fifo` | No burnout, cooldown respected |
| `./codexion 5 3000 200 200 200 10 800 fifo` | Burnout at ≈3000 (see *Blocking cases handled*) |
| `./codexion 4 3000 200 200 200 10 800 fifo` | Heavy queueing, no burnout |

### Checking threads and memory (Linux)

```sh
valgrind --tool=helgrind ./codexion 5 2000 200 200 200 3 0 fifo
valgrind --tool=drd ./codexion 5 2000 200 200 200 3 0 edf
valgrind --leak-check=full ./codexion 5 2000 200 200 200 3 0 fifo
make re CFLAGS="-Wall -Wextra -Werror -pthread -g -fsanitize=thread"
./codexion 5 3000 200 200 200 5 400 edf
make re
```

Valgrind slows the program down a lot, so use generous timings there.

## Resources

- The Open Group Base Specifications (POSIX): `pthread_mutex_lock`, `pthread_cond_wait`,
  `pthread_cond_signal`, `gettimeofday`.
- R. and A. Arpaci-Dusseau, *Operating Systems: Three Easy Pieces*, chapters on locks, condition
  variables and common concurrency bugs (ostep.org).
- E. G. Coffman, M. Elphick, A. Shoshani, "System Deadlocks", *ACM Computing Surveys* 3(2), 1971.
- E. W. Dijkstra, "Hierarchical Ordering of Sequential Processes" (EWD310), the dining philosophers
  problem.
- C. L. Liu, J. W. Layland, "Scheduling Algorithms for Multiprogramming in a Hard-Real-Time
  Environment", *Journal of the ACM* 20(1), 1973 (EDF).
- Cormen, Leiserson, Rivest, Stein, *Introduction to Algorithms*, chapter 6 (binary heaps and
  priority queues).
- Valgrind user manual, Helgrind and DRD chapters; Clang ThreadSanitizer documentation.

### AI usage

Claude (Anthropic), through Claude Code, was used for:

- **Analysis and design:** reading the subject, the Norm and the evaluation sheet, comparing three
  independent design proposals, and choosing the arbitration scheme.
- **Implementation:** drafting the C sources, the Makefile and this README.
- **Testing:** writing throwaway log-checking scripts (format, dongle duplication, cooldown,
  burnout lateness) and running the evaluation benchmarks.

## Blocking cases handled

- **Deadlock (Coffman's conditions).** Deadlock needs mutual exclusion, hold-and-wait, no preemption
  and circular wait at the same time. Here a coder never holds one dongle while waiting for the
  other: the arbiter grants both dongles in one critical section, or neither. That removes
  **hold-and-wait**, and without it there can be no circular wait.
- **Lock-order deadlock.** Every thread takes mutexes in one global order:
  `print_lock → queue_lock → dongle[i].lock (ascending i) → state_lock`. The two dongle mutexes are
  always locked lowest index first. No cycle exists in the lock graph.
- **Starvation and liveness under `edf`.** A waiting coder becomes *urgent* when its deadline is
  closer than `time_to_compile + dongle_cooldown + 10 ms`. Urgent requests are examined first, and
  an urgent coder that can't be served yet **reserves** its dongles so that no less urgent
  neighbour takes them. Under `edf` a neighbour can overtake a waiting coder at most once per wait.
- **Dongle cooldown.** On release, `free_at = release_time + dongle_cooldown` (in µs) is stored
  under the dongle's mutex. A grant requires `now >= free_at` for both dongles. Because "is
  debugging" is printed before the release, the cooldown also holds between the printed
  timestamps.
- **Precise burnout detection.** The monitor checks every coder every 0.5 ms. A coder burns out when
  `now - last_compile_start >= time_to_burnout`, whatever it is doing. The line is printed within
  about 1 ms of the deadline (the limit is 10 ms). `last_compile_start` is exactly the printed "is
  compiling" timestamp, so the log arithmetic matches the program's. A coder granted its dongles
  after its deadline already passed does not start compiling, so the log never shows a compile
  after a burnout.
- **Log serialization.** Every line is printed under `print_lock`, with its timestamp taken inside
  the lock, so lines never interleave and timestamps never go backwards. The two "has taken a
  dongle" lines and "is compiling" are printed in one critical section.
- **"burned out" is the last line.** The monitor sets `stop` and prints the burnout line while
  holding `print_lock`. Every other print checks `stop` under the same lock.
- **Single coder.** One coder means one dongle on the table. The coder can never hold two, waits,
  and burns out at `time_to_burnout`. The same mutex is never locked twice.
- **Shutdown.** On stop, the monitor signals every coder's condition variable while holding
  `queue_lock`, so no waiting coder misses the wake-up. Sleeping coders sleep in slices of at most
  1 ms and check `stop` between slices. `main` joins every thread, then destroys every mutex and
  condition variable and frees all memory.
- **Infeasible parameters.**
  - `5 500 200 200 200 …`: one compile + debug + refactor cycle takes 600 ms, more than 500, so a
    burnout is unavoidable.
  - `5 3000 200 200 200 10 800 …`: each compile makes its two dongles unusable for
    200 + 800 = 1000 ms. At t≈0 an arbiter that hands free dongles to waiting coders starts two
    coders (the most a 5-ring allows at once). All five coders then need a compile start in
    [1000, 3000), with neighbours at least 1000 ms apart. That would require 2-colouring an odd
    cycle, which is impossible, so one coder burns out at ≈3000 ms under `fifo` and `edf` alike. A
    burnout-free schedule exists only by leaving free dongles idle while coders wait (compile starts
    500 ms apart in the order 1, 4, 2, 5, 3), which neither policy does. With 4 coders the same
    parameters run without burnout.
- **`fifo` vs `edf` ordering.** With identical timings for every coder, a coder's request time and
  its deadline are both its last compile start plus a constant. So arrival order equals deadline
  order between competing neighbours, and both policies grant in the same order. The policies
  differ in code (`src/policy.c`) and diverge as soon as requests and deadlines are not in the same
  order.

## Thread synchronization mechanisms

| Primitive | Protects | Used by |
|---|---|---|
| `dongle[i].lock` (`pthread_mutex_t`, one per dongle) | `held`, `free_at` of that dongle | arbiter (grant), coder (release) |
| `queue_lock` (`pthread_mutex_t`) | the request heap, tickets, reservations, each coder's `granted` and `deadline` | coders (file a request, wait), monitor (re-arbitrate) |
| `coder.cond` (`pthread_cond_t`, one per coder) | wake-up of that coder when it is granted its dongles or the simulation stops | only its coder waits on it; always used with `queue_lock` and signalled while holding it |
| `state_lock` (`pthread_mutex_t`) | `last_start`, `compiles` of every coder, the `stop` flag | coders, monitor |
| `print_lock` (`pthread_mutex_t`) | standard output | every log line |

Lock order: `print_lock → queue_lock → dongle locks (ascending) → state_lock`.

**Coders and the arbiter.** A coder files a request (`heap_push` under `queue_lock`), runs the
arbiter once, then waits on its own `cond` until its `granted` flag is set or the simulation stops.
The arbiter pops every pending request in priority order. For each one, it locks the two dongle
mutexes and grants both dongles only if both are free and cooled down. Coders never talk to each
other directly: a coder only touches its own request and its own `granted` flag. The `granted` flag
plus a signal on that coder's `cond` act as the custom event between the arbiter and the coders.
Only the granted coder is woken. Because each condition variable has a single waiter, glibc never
runs its internal "stolen wake-up" path, which Helgrind reports as a dubious signal when many
threads share one condition variable.

**Coders and the monitor.** The coder writes `last_start` and `compiles` under `state_lock`, and the
monitor reads them under the same lock. The monitor raises `stop` under `print_lock` +
`state_lock`, then signals every coder's `cond`. When a compile brings the last coder to the
required count, that coder raises `stop` itself, so no line follows the completion.

Examples of races that are prevented:

1. **Two neighbours both see the shared dongle as free.** Only the arbiter grants dongles, while
   holding `queue_lock` and both dongle mutexes, and it marks them `held` before releasing those
   locks.
2. **A line printed after "burned out".** `stop` is set while `print_lock` is held, and every
   printer re-checks `stop` under `print_lock` before printing.
3. **A compile starting at the instant the monitor declares a burnout.** Both decisions are taken
   under `print_lock` → `state_lock` with the same predicate
   (`now - last_start >= time_to_burnout`), so exactly one of them wins.
4. **A coder missing its wake-up.** The coder checks `granted` and `stop` while holding
   `queue_lock`, and `pthread_cond_wait` releases that lock atomically. Grants and the stop signal
   are sent while holding `queue_lock`.
