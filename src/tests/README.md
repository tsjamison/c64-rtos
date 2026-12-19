# RTOS BASIC API tests

BASIC programs that exercise `USR(1)`–`USR(5)`. Each program prints one `pass` or `fail` line per check and a total at the end.

## Running

The built programs are in `release/` next to `rtos`: `test1` to `test17` and `knownbugs`. `test12` also loads `test12ml`. `test10` also loads `test10ml`, its machine-language part. Each one starts with `load"rtos",8,1`, so `rtos` must be on device 8, the same way `demo` works.

```
load"test1",8
run
```

You need an REU. Test 5's second part needs at least 10 tasks (a 512KB REU), and skips itself on smaller REUs.

## Running headless

`tools/c64run.py` runs a program from `release/` in VICE without a screen: PAL `x64sc`, 1MB REU, warp mode, with `release/` as drive 8. It types `load"<name>",8` and `run`, reads the C64 screen through VICE's remote monitor about once a second, and prints it as text when `passed,` appears. Each test takes about 10 seconds.

```
bash tools/setup-vice.sh                 # once per session: unpacks 64tass and VICE into ~/opt
python3 tools/c64run.py test1            # one test
python3 tools/c64run.py --all            # test1..test17 and a summary (about 3 minutes)
python3 tools/c64run.py knownbugs --keys '3\n' --until error
python3 tools/c64run.py knownbugs --keys '1\n' --until error --regs
```

`--ntsc` runs an NTSC C64 instead of PAL; task switches land in different places, so run both. `--after KEYS` types more keys once `--until` is seen and shows the screen again (`--after 'print 1\n'`). `--brk ADDR` sets a VICE breakpoint (once `--brkarm TEXT` is on screen, if given) and, when it hits, prints the registers and runs each `--brkmon CMD`. `--regs` prints the CPU registers at the end, and `--mon CMD` runs any VICE monitor command (for example `--mon "m d011 d011"`). `--drive DIR` uses another folder as drive 8. The setup script needs `archive.ubuntu.com` allowed and the C64 ROMs in `tools/roms` (not in git).

To rebuild a PRG without VS64:

```
python3 src/tests/bas2prg.py src/tests/test1.bas release/test1
64tass -o release/test10ml src/tests/test10.asm      # test10's ML part
64tass -o release/test12ml src/tests/test12.asm      # test12's ML part
```

`bas2prg.py --check file.bas` only reports problems: lines out of order, lines over 80 screen characters and unbalanced quotes.

## The tests

| Program | Covers | Checks |
| --- | --- | --- |
| `test1` | `USR(1)`, `(2)`, `(3)`, `(5)`, `(6)`, `(8)`, `(11)`, `(12)`, `(13)`, `(14)` with a single task | Task ID, max tasks, task state, FORBID/PERMIT nesting, old priority and co-op returned, `USR(12),TASK` and `USR(13),TASK` getting the value without changing it, signal set returned, sending and receiving a message, an empty message, a 15-byte message filling its own queue and the next send returning -1, message boundaries kept, two 7-byte messages filling the queue and wrapping round |
| `test2` | `USR(2)`, `USR(3)`, `USR(5)` | Parent and child return values, child's copy of the parent's variables, a task ending itself, ending another task, a freed slot reused, a child starting with its parent's priority and co-op |
| `test3` | `USR(22)` | 1s and 5s sleeps timed with the CIA TOD clock, timer signal returned, other tasks running during a sleep, `USR(22),0` yielding, two sleepers waking in order |
| `test4` | `USR(20)`, `USR(21)` | Wait state, signals outside the mask not waking, the waking signal returned, a pending signal ending a wait at once, unmatched signals kept, yield, application signal 8 |
| `test5` | `USR(23)` | Any bit set, AND mask, EOR mask. Part 2 runs WAITM in task 2 and task 9 at once (the old `POKER0` overflow) |
| `test6` | `USR(30)`, `USR(31)` between tasks | Consumer waiting on an empty queue, two messages read separately, each task reading only its own queue, two producers sending ten 10-byte messages each (so writers wait for room) and every message arriving whole, a writer to a full queue getting -1 when the reader ends, an empty message waking a waiting reader |
| `test7` | `USR(10)`, `USR(11)`, `USR(12)`, `USR(13)` | A higher priority starving lower ones, equal priority in separate co-ops sharing time, one co-op running one task, the co-opted state, FORBID stopping pre-emption, other tasks pre-empting each other while a forbidden task sleeps |
| `test8` | Scheduler and co-op owners | A lone task waking from a sleep and a yield, and showing running (2) afterwards; a co-op mate not cutting in after a lone yield; a busy owner blocking its mate (7); a pre-empted owner showing 8; ending or moving the owner freeing the co-op |
| `test9` | Former open issues | The FORBID count leaking into another task across a wait, or outliving a task that ends while forbidden; a reused slot inheriting the old task's timer, signals and priority; a queue signal with an empty queue; two waiting `USR(31)` calls keeping their own lengths; `USR(31),0` overwriting strings |
| `test10` | The machine-language jump table: FORK, ADD_TASK, END_TASK, GET_TID, SIGNAL_IRQ, VERSION, MAXTASKS, ENQUEUE, DEQUEUE | Called with `SYS` from routines in `test10.asm` (loaded at `$9E00`). FORK: the parent returns with the new ID, the child runs its own code and gets its ID from GET_TID. END_TASK ends another task, and a bad ID returns carry set. ADD_TASK: the parent returns, the task starts with A = 255 and ends at its final `RTS`, and `USR(4)` gets the A it left there (77) as its exit code. FORK with no free slot returns carry set and leaves the FORBID level as it was. SIGNAL_IRQ called with IRQs masked leaves them masked and wakes a task waiting in `USR(20)`. VERSION returns 100 and MAXTASKS the same as `USR(6)`; ENQUEUE of "OK" to the task's own queue and DEQUEUE read it back (routine at `$9F40`) |
| `test11` | Memory shared by all tasks (GLOBALS) | TI keeps counting while the task sleeps and another runs, TI$ set by one task shows in another, a key put in the buffer by one task is read by another's GET |
| `test12` | `USR(14)` quantum | Task 0 starts with 4, get and set, FORK and ADD_TASK inheriting it. Two busy machine-language tasks (`test12.asm`) of equal priority in their own co-ops count each takeover for 2 seconds: about 120 switches with quantum 1, about 30 with 4, none with 0. The main task, one priority higher, still wakes from a sleep on time while a quantum-0 task runs |
| `test13` | Task switches during BASIC's garbage collection | Lowers MEMSIZ to give a small string space, then two tasks of equal priority (quantum 4) keep replacing 20 strings for 20 seconds, so garbage collection runs often and lasts many jiffies, and check them regularly. Switching BASIC tasks mid-statement made strings come back wrong, or lost a new array (`?BAD SUBSCRIPT ERROR`). Each task must finish at least one check round. Slow: about 25 seconds |
| `test14` | Switching BASIC tasks between statements | A priority-1 task's 30-jiffy sleeps end on time (at most 32) while two BASIC busy loops run; a task waiting in INPUT doesn't stop the others |
| `test15` | The string margin below FRETOP | Task P prints a 255-character temporary string (`a$+b$`) at the top of the screen three times and checks every cell, while task B churns strings in the same small string space at quantum 1, so switches land inside PRINT's KERNAL output. With no margin, P's printing goes wrong and it crashes; with 256 bytes it passes. Slow: about 60 seconds |
| `test16` | Timeouts | Task 0 runs at priority 1 beside a keeper task. `USR(20)`, `USR(23)` and `USR(31)` with T = 30 return 0 or "" after 29-36 jiffies, and with T = 0 at once; T = 0 still sees a signal, match or message that is already there. A signal that ends a wait early leaves no deadline behind. 65535 waits for ever, but a signal still wakes the task; `USR(22),65535` sleeps for ever. `USR(31),60` woken every 10 jiffies by queue signals with no message still returns "" after 58-70 jiffies. `USR(30)` to a full queue returns -1 after T, or at once for T = 0 |
| `test17` | Join and exit codes | Task 0 runs at priority 1, without a keeper. `USR(4)` waits for a task that ends itself with `USR(3),USR(1),42` and gets 42; again at once once it has ended; 0 at once for a never-used slot. With T = 30 or 0 on a running task it returns -1 after T or at once. `USR(3),task,7` ends another task with code 7, and no code gives 0. Two joiners of one task both get its code. A joiner still gets the code when FORK reuses the slot before the joiner runs, and joining the reused slot then waits for the new task |
| `knownbugs` | Issues a test can't check safely | A menu: FORK with no free slot, `USR(200)`, a task ID past the arrays, a co-op over 15, the idle border stripes, a 16-byte `USR(30)` message, a free USR number. Each choice says what fixed and open look like |

Most `knownbugs` choices hang or crash the machine while their issue is open. Reset after each.

### Results with the Nov 22 code

Run headless in VICE on Nov 22, with message queues (`claude/queue-spec.md` in the project): all 93 checks pass. `test10` (Nov 30) adds 14 machine-language checks and `test11` 4 checks of the shared clock and keyboard. With the get forms of `USR(12)` and `USR(13)` (Dec 1, 3 more checks in `test1`), all 114 pass. With quantum (`test12`, 8 checks), all 122 pass. With BASIC tasks switched only between statements (`test13` and `test14`, 6 checks), all 128 pass. With `test15` (2 checks of the 256-byte string margin), all 130 pass. With PERMIT keeping the I flag and SIGNAL_IRQ (Dec 2, 2 more checks in `test10`), all 132 pass on PAL and NTSC. With the USR table renumbered in tens (Dec 2, `USR(0)` VERSION checked in `test1`), all 133 pass on PAL and NTSC; `test14`'s INPUT check now keeps task 0 at priority 1, so an equal task's quantum doesn't count against its 32-jiffy limit. With timeouts (Dec 5, `test16`, 16 checks), all 149 pass on PAL and NTSC. With Join (Dec 9, `test17` with 11 checks and 1 more in `test10`), and the fixtures moved to `$9E00–$9FFF`, all 161 pass on PAL and NTSC. With the jump table in USR() order plus VERSION, MAXTASKS, GET/SET_QUANTUM, GET_STATE, ENQUEUE and DEQUEUE (Dec 19, 3 more checks in `test10`), all 164 pass on PAL and NTSC. With one register convention for the jump table (Dec 19: task in X, values and results in A; test10 and test12 updated), all 164 pass on PAL and NTSC. `knownbugs` choice 6 gives `?ILLEGAL QUANTITY ERROR` as expected.

`knownbugs` on the same day:

| Choice | Result |
| --- | --- |
| 1 FORK with no free slot | `?OUT OF MEMORY`, then READY with interrupts on (I flag clear): no freeze |
| 2 `USR(200)` | `?ILLEGAL QUANTITY ERROR`: fixed (issue 7) |
| 3 `USR(21),200,1` | `?ILLEGAL QUANTITY ERROR`: fixed (issue 10) |
| 4 `USR(13),0,16` | `?ILLEGAL QUANTITY ERROR`: fixed |
| 5 Idle border stripes | Border stripes while task 0 sleeps alone, screen stays on (`$D011` = `$1B`): fixed, the RTOS no longer blanks the screen |
| 6 `USR(30)` with a 16-byte string | `?ILLEGAL QUANTITY ERROR`: messages are 0-15 bytes |
| 7 `USR(7)`, a free number | `?ILLEGAL QUANTITY ERROR` |
| 8 `USR(4),USR(1)`, joining yourself | `?ILLEGAL QUANTITY ERROR` |

## How the tests work

- **Shared mailbox.** Tasks report results by poking `$9F00–$9F3F` (`mb`). Line 5 of each test lowers the top of BASIC (MEMSIZ) to `$9E00`, so `$9E00–$9FFF` is not swapped per task: the mailbox, and the machine code of test10 and test12 at `$9E00`. (Until Dec 9 this was `$CF00` and `$CE00`, above the RTOS, which has since grown into that space.) The harness fills it with 255 at the start, so 255 means "not reported yet".
- **Keeper task.** Most tests start a busy task (`gosub 9100`) so a sleeping task always has another task to switch to. Parts of tests 8 and 9 run without it on purpose: test 8 checks a task running alone, and in test 9 a busy task would hog the CPU while FORBID leaks.
- **Predictable children.** Every fork is `t=usr(2)`: the parent gets the child's ID in `t`, and the child gets 255, so `if t=255 then` sends the child to its own code. A forked child starts with its parent's priority and co-op. `gosub 9600` finds the slot the next `USR(2)` will use, so the parent knows the child's ID (`nx`) before forking, and sets `cn`, the co-op to give it (its own by default). Right after the fork, `gosub 9640` moves child `t` to co-op `cn` at priority 0, so children are pre-emptive. The child can't run before that, because it starts in the parent's co-op. A test that wants a child in another co-op sets `cn` between the two calls. `gosub 9650` finds the slot without any of this; test 9 uses it to check what a reused slot starts with.
- **Timeouts.** Waits on a mailbox byte (`gosub 9400`) or a task state (`gosub 9500`) give up after about 5 seconds, so a broken call shows up as a `fail` and not a hang.
- **Harness copies.** Lines 8999 onwards are the same in every program. `harness.bas` is the master copy; paste changes into each test.

Keep `USR` calls in their own assignment (`s=usr(5),c:ok=s=2`). Comparing directly (`ok=usr(5),c=2`) makes BASIC read `c=2` as the parameter.
