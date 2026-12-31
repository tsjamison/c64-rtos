# c64-rtos
Multitasking library module for Commodore 64 8-bit computer, inspired by FreeRTOS and Amiga OS.

Version 1.0 2026-12/31

## Description

This is a toolkit to add multi-tasking support to the Commodore 64. It extends BASIC with functionality accessed via the USR() functions.

> **Flashing colors.** The RTOS makes the screen border flash. Read the [photosensitive seizure warning](photosensitive-seizure-warning.md) before you run anything.

## Getting started

* [Quick start](QUICKSTART.md): set up an emulator, run a demo and build an assembly program.
* [Beginner tutorial](tutorials/beginner/README.md): learn RTOS concepts in BASIC, with no multitasking experience needed.
* [Advanced tutorial](tutorials/advanced/README.md): for readers who know RTOS concepts. Build a game with BASIC, assembly and an interrupt handler.

## BASIC API

The following RTOS BASIC functions are implemented. They are grouped in tens: 0-9 tasks, 10-19 scheduling, 20-29 signals and waiting, 30-39 messages. Numbers not listed are free for later versions and give ?ILLEGAL QUANTITY ERROR.

| FUNCTION   | USR Command           | Description |
| ---------- | --------------------- | ----------- |
| VERSION    | USR(0)                | API version: 100 for 1.0 |
| GET_TID    | USR(1)                | Returns Task ID of currently running Task |
| FORK       | USR(2)                | Creates a new Task based off of current Task with a copy of BASIC RAM [fork()](https://en.wikipedia.org/wiki/Fork_(system_call)) |
| REMTASK    | USR(3)[,TASK[,CODE]]  | End Task, with an exit code                      |
| JOIN       | USR(4),TASK[,T]       | Wait for a task to end; returns its exit code    |
| STATE      | USR(5),TASK           | Returns Task State of TASK                |
| MAXTASKS   | USR(6)                | Maximum number of tasks                   |
| FORBID     | USR(10)               | forbid task rescheduling until a matching PERMIT |
| PERMIT     | USR(11)               | permit task rescheduling                         |
| SETPRI     | USR(12),TASK[,PRI]    | Get/Set Task Priority. High priority tasks prevent low priority tasks from running |
| SETCOOP    | USR(13),TASK[,COOP]   | Get/Set Task Co-op. Tasks in same co-op are co-operative. Tasks in different co-ops are pre-emptive |
| SETQTM     | USR(14),TASK[,QUANTUM] | Get/Set Task Quantum. 1=FreeRTOS, 4=AmigaOS 2.0+, 16=AmigaOS 1.3 |
| WAIT       | USR(20),MASK[,T]      | Set Task to sleep, waiting for a signal in the mask to wake it up |
| SIGNAL     | USR(21),TASK,SIG_SET  | Signals a Waiting Task                    |
| SLEEP      | USR(22),JIFFIES       | Sleeps current task for x Jiffies         |
| WAITM      | USR(23)ADDR,AND[,EOR[,T]] | Multitasking-friendly WAIT: sleep until memory matches |
| NQ         | USR(30)STR,TASK[,T]   | eNQueue a message on TASK's queue         |
| DQ         | USR(31)[,T]           | DeQueue the next message from own queue   |

### Renumbered in v1.0
v1.0 renumbered the USR functions into the groups above, so programs written for v0.9 need their USR numbers changed:

| v0.9 | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 |
| ---- | - | - | - | - | - | - | - | - | - | - | -- | -- | -- | -- | -- | -- |
| v1.0 | 1 | 2 | 10 | 11 | 3 | 12 | 13 | 20 | 21 | 22 | 23 | 30 | 31 | 6 | 5 | 14 |

A program can check for the v1.0 numbers: v0.9's USR(0) returns the task ID (0-15).
```
10 if usr(0)<100 then print"needs c64 rtos 1.0":end
```

### USR(0) - VERSION
Returns the API version, major × 100 + minor: 100 for 1.0. USR(0) will always be VERSION, whatever else changes.

Parameters: <None>  
Returns: API version

Example:
```
print usr(0)
```

### USR(1) - GET TASK ID
Returns Task ID of the currently running process.

Parameters: <None>  
Returns: Task ID

Example:
```
print usr(1)
```

### USR(2) - FORK
Creates a new Task based off of current Task with a copy of BASIC RAM [fork()](https://en.wikipedia.org/wiki/Fork_(system_call))

Parameters: <None>  
Returns: Task ID

Example:
```
t=usr(2)
```
This duplicates the current process, with the task number getting returned.
This results in now two copies of the program getting executed at the same time.
The original copy usr(2) returns the newly allocated ID. The newly created copy returns 255.

The new task starts with the parent's priority and co-op, and with no pending signals, sleep timer or wait. Because it shares the parent's co-op, it can't run until the parent waits or yields, or until it is moved to another co-op with USR(13).

### USR(3)[,TASK[,CODE]] - END TASK
Ends the task specified by the optional parameter, or ends the task of the caller
if the task ID is not provided. CODE is its exit code, which USR(4) returns.
Ending a task slot that is already unused does nothing.

Parameters:  
    TASK - Task ID (Optional)  
    CODE - exit code 0-255 (Optional, 0 if not given)  
Returns: 0

Example:
```
q=usr(3),usr(1),5:rem end this task with exit code 5
```

A BASIC task ends only through USR(3). One that runs off the end of its program, or reaches END, stops at READY but stays a task (and its cursor keeps flashing), so nothing that joins it sees it end. A machine-language task started with ADD_TASK ends with RTS, and the accumulator at that RTS is its exit code.

### USR(4),TASK[,T] - JOIN
Waits until TASK ends, and returns its exit code. T is an optional timeout (see Timeouts).

Parameters:  
    TASK - Task ID. The running task's own ID gives ?ILLEGAL QUANTITY ERROR: it would wait for ever  
    T - optional timeout  
Returns:  
    0-255 - TASK's exit code  
    -1 - T ran out while TASK was still running

If TASK has already ended, USR(4) returns its exit code at once, without yielding. A slot that has never held a task returns 0, like a task that ended with code 0. The slot keeps the code until FORK or ADD_TASK uses it again, so several tasks can join the same task, and a task can be joined after it ended. Once the slot is reused, USR(4) on it waits for the new task: join a task you started, and only once.

Example:
```
10 t=usr(2):if t=255 then 100
20 r=usr(4),t:print"task";t;"ended with";r:end
100 rem ... the task's work ...
110 q=usr(3),usr(1),42
```

### USR(5),TASK - Return task state of given TASK

RTOS_TS_INVALID = 0  
RTOS_TS_RUN     = 2  
RTOS_TS_READY   = 3  
RTOS_TS_WAIT    = 4  
RTOS_TS_COOPTED = 7  
RTOS_TS_PREEMPT = 8  

RTOS_TS_COOPTED means the task is ready but another task holds its co-op. RTOS_TS_PREEMPT means the task holds its co-op but was pre-empted by a task in another co-op.

TS_ADDED (1), TS_EXCEPT (5) and TS_REMOVED (6) are defined in the source but not currently used.

Parameters:  
    TASK - Task ID to get task state  
Returns: task state

### USR(6) - Return Maximum number of tasks the system supports

Example:
```
print usr(6)
```

### USR(10) - FORBID
Prevents other tasks from being scheduled to run by the dispatcher, until a matching Permit() is executed.

Parameters: <None>  
Returns: Current Forbid level. Need that many PERMIT to re-enable task switching.

Each task has its own Forbid level, as in AmigaOS. If a task waits or sleeps while forbidden (USR(20), USR(22), USR(23) or USR(31)), the other tasks run and pre-empt each other normally, and the task's Forbid level is back when it resumes. A new task starts at level 0, and a task that ends while forbidden takes its level with it. FORBID and PERMIT only change the calling task's level.

### USR(11) - PERMIT
Allows other tasks to be scheduled when paired with matching FORBID.

Parameters: <None>  
Returns: Current Forbid level. Need that many PERMIT to re-enable task switching.
0 means that task switching is enabled.

### USR(12),TASK[,PRI] - Get/Set Priority
Gets or sets the priority of the task given by the parameter.
The next task that is ready task with the highest priority
will be scheduled to run.

Parameters: Task ID, and optionally the new priority. Without it, the priority is left as it is.  
Returns: The priority before the call

Example:
```
p=usr(12),t:rem get task t's priority
o=usr(12),t,2:rem set it to 2; o = the old priority
```

### USR(13),TASK[,COOP] - Get/Set Co-op
Gets or sets the co-op of the task given by the parameter.
A task can not interrupt another task in the same co-op, but may interrupt tasks in other co-ops.

Co-ops are numbered 0-15; any other value gives ?ILLEGAL QUANTITY ERROR. Every task starts in co-op 0, so tasks are cooperative until they are put in different co-ops.

A co-op is held by the task in it that last ran, until that task waits, yields or ends. While it is held, the other tasks in that co-op can't run, even if the holder is pre-empted by a task in another co-op. Moving a task to another co-op releases the old one.

Parameters: Task ID, and optionally the new co-op (0-15). Without it, the task stays where it is.  
Returns: The co-op before the call

Example:
```
c=usr(13),t:rem get task t's co-op
o=usr(13),t,t:rem move it to its own co-op; o = the old one
```

### USR(14),TASK[,QUANTUM] - Get/Set Quantum
Gets or sets the task's quantum: how many jiffies it may run before a task of the same priority in another co-op can take over.

* A higher-priority task pre-empts at once, whatever the quantum.
* A quantum of 0 means no time limit: the task runs until it waits, yields or ends, or a higher priority pre-empts it. Tasks of equal or lower priority don't run meanwhile.
* Task 0 starts with 4, like AmigaOS 2.0+. A new task (USR(2), ADD_TASK) gets its parent's quantum.
* A task gets a full quantum each time it is switched in. A new value takes effect from its next quantum.
* While a task has quantum left, it keeps the CPU even when a task of the same priority is woken by a signal: that task runs when the quantum ends.

Larger quanta mean fewer task switches, and so less time spent copying task memory to and from the REU.

Parameters: Task ID, and optionally the new quantum (0-255 jiffies)  
Returns: The quantum before the call

Example:
```
q=usr(14),t:rem get task t's quantum
o=usr(14),t,1:rem switch every jiffy, like FreeRTOS
```

### Timeouts
USR(4), USR(20), USR(23), USR(30) and USR(31) take an optional timeout T, in jiffies (1/60th of a second), as their last parameter:

* No T, or T = 65535: wait for ever, as without a timeout.
* T = 1-65534: give up after T jiffies.
* T = 0: don't wait. The call checks, yields once to the other tasks, checks again, and then gives up.

When the time runs out, the call checks once more before it gives up, so a signal, match or message that arrives just then still counts. A timeout covers the whole call: if USR(30) or USR(31) wakes up and has to wait again, the time keeps running. T over 65535, or negative, gives ?ILLEGAL QUANTITY ERROR.

| Call | Returns on a timeout |
| ---- | -------------------- |
| USR(20),MASK,T | 0 |
| USR(23)ADDR,AND,EOR,T | 0 |
| USR(30)STR,TASK,T | -1, the message not sent |
| USR(31),T | "", the same as an empty message |
| USR(4),TASK,T | -1 |

Because the timeout is read as ",T" after the call, put a USR call that takes one at the end of a PRINT list, or in its own assignment: `print usr(31),x` reads x as the timeout.

Machine code sets a timeout by calling TIMEOUT (`$C042`, A = jiffies hi, Y = jiffies lo, the same as SLEEP) just before WAIT, WAIT_MEMORY, ENQUEUE, DEQUEUE or JOIN (see Machine-language API). They return 0 (WAIT, and Y from WAIT_MEMORY) or carry set (ENQUEUE, DEQUEUE, JOIN) on a timeout.

### USR(20),MASK[,T] - Wait
This function will cause the current task to suspend waiting for
one or more signals.  When one or more of the specified signals
occurs, the task will return to the ready state, and those signals
will be cleared.

If a signal occurred prior to calling Wait(), the wait condition will
be immediately satisfied, and the task will continue to run without
delay.

The function takes a bit mask as an argument, specifying which of the task's 8 available signals it is interested in.
The task resumes execution when any of the specified signals are sent to it by another task, an interrupt, or an I/O event. The Wait call returns a mask indicating which signals were active when the task awoke, allowing the program to determine the cause of the event.

This function is considered "low level".  Its main purpose is to
support multiple higher level functions like Sleep and WaitMem.

Parameters: MASK, and optionally a timeout T (see Timeouts)  
Returns: bit-mask of signals that awoke the task, or 0 if T ran out first

Example:
```
s=usr(20),3,120:rem wait up to 2 seconds for signal 1 or 2
if s=0 then print"no signal"
```

### USR(21),TASK,SIG_SET - Signal
This function signals a task with the given signals.  If the task
is currently waiting for one or more of these signals, it will be
made ready and a reschedule will occur. If the task is not waiting
for any of these signals, the signals will be posted to the task
for possible later use. A signal may be sent to a task regardless
of whether its running, ready, or waiting.

This function is considered "low level".  Its main purpose is to
support multiple higher level functions like Sleep and WaitMem.
7654 3210

RTOS_JOIN_SIGNAL  = $80  (1 << 7)
RTOS_TIMER_SIGNAL = $40  (1 << 6)
RTOS_WAITM_SIGNAL = $20  (1 << 5)
RTOS_QUEUE_SIGNAL = $10  (1 << 4)

The 4 signals in the lower nibble are available for application use.

Parameters:  
    task - the task to be signalled  
    signals - the signals to be sent  
Returns: The task's signal set after the signal is posted.

### USR(22),JIFFIES - Sleep
Puts the running task to sleep for so many JIFFIES (1/60th of a second), 60 JIFFIES for 1 second.
0 just yields to the other tasks. 65535 sleeps for ever: the task stays asleep until another task ends it with USR(3).

Parameters:  
    JIFFIES - 0-65535 JIFFIES  
Returns:  64 (the timer signal), or 0 for a yield

### USR(23)ADDR,AND[,EOR[,T]] - WAIT MEMORY
This function works identically to the WAIT command, but does so in a multitasking-friendly way. The task will sleep until the address matches the given AND and EOR bits: until (PEEK(ADDR) EOR EOR) AND AND is not 0.

Parameters:  
    ADDR  
    AND  
    EOR - optional, 0 if not given. Needed when a timeout is given  
    T - optional timeout (see Timeouts)  
Returns: (PEEK(ADDR) EOR EOR) AND AND, which is never 0; or 0 if T ran out first

Example:
```
d=usr(23)56320,16,16,300:rem fire on joystick 2, or 5 seconds
if d=0 then print"too slow"
```

### USR(30)STR,TASK[,T] - Send STR as a message to TASK's queue

Each task has its own 16-byte queue of messages. Any task can send to any task's queue, its own included; only the task itself can read it, with USR(31).
A message is 0-15 bytes. In the queue it takes one length byte plus its bytes, so one 15-byte message, two 7-byte messages or sixteen empty ones fill a queue.

Parameters:  
    STR - The message, 0-15 bytes. Longer gives ?ILLEGAL QUANTITY ERROR  
    TASK - Task whose queue gets the message. It is sent the queue signal (16)  
    T - optional timeout (see Timeouts)  
Returns: LEN(STR), or -1 if the message was not sent.

A message is sent whole or not at all, so messages from different tasks never mix.
If the queue doesn't have room, USR(30) waits until TASK has read enough.
It returns -1 without sending if TASK is the running task and its own queue lacks room (nobody else could empty it), if TASK ends while it waits, or if T runs out first.
An empty string sends an empty message: use it to wake a task waiting in USR(31).
If TASK is waiting in USR(31), it runs straight away if its priority allows.

Example:
```
a=usr(30)"hello",0
b$="world!"
b=usr(30)b$,0
```
a will have 5, and b will have 6

### USR(31)[,T] - Receive the next message from the task's own queue

Parameters: optionally a timeout T (see Timeouts)  
Returns: the message as a string ("" for an empty message, or if T ran out first).

Waits until the running task's queue holds a message, then returns it. With T = 0 it doesn't wait: `a$=usr(31),0` returns "" if the queue is empty. Programs that need to tell a timeout from an empty message don't send empty messages. Each call returns exactly one message, as it was sent.
A new task starts with an empty queue.
The queue signal (16) only means "the queue changed": it is not kept set while messages are waiting, so check with USR(31), not USR(20),16.

Example:
```
a=usr(30)"hello",0:a=usr(30)"world!",0
a$=usr(31):b$=usr(31)
```
a$ will have "hello", and b$ will have "world!"

## Machine-language API

Machine code calls the RTOS through a jump table at `$C000`, in the same order as the BASIC USR() functions, with the machine-code-only entries beside their BASIC relatives. `include/c64rtos.inc` defines the addresses: include it rather than copying them. It also defines the constants the calls take and return (the task states, the signals, RTOS_NO_TASK, RTOS_TIMEOUT_FOREVER and RTOS_TIMEOUT_NOW, JOIN's failure codes, RTOS_API_VERSION and the limits), and names for the zero page addresses used for parameters (RTOS_MSGPTR, RTOS_WAITADDR, RTOS_WAITAND, RTOS_WAITEOR). Machine-language tasks must live in memory that is not swapped per task: above a lowered MEMSIZ (the top of BASIC), as the tests do with `$9E00-$9FFF`.

| Entry           | Address | BASIC     | In | Out |
| -----           | ------- | -----     | -- | --- |
| RTOS_INIT       | `$C000` | SYS 49152 | | |
| RTOS_VERSION    | `$C003` | USR(0)    | | A = API version |
| RTOS_GETTID     | `$C006` | USR(1)    | | A = running task |
| RTOS_FORK       | `$C009` | USR(2)    | | C clear: A = new task in the parent, `$FF` in the child; C set: no free slot |
| RTOS_ADDTASK    | `$C00C` |           | A = start hi, Y = start lo | C clear: A = new task; C set: no free slot. The task starts with A = `$FF`; its final RTS ends it, with A as its exit code |
| RTOS_ENDTASK    | `$C00F` | USR(3)    | A = exit code, X = task | C set: not a task ID. Doesn't return if X is the running task |
| RTOS_JOIN       | `$C012` | USR(4)    | X = task | C clear: A = exit code; C set: A = `$FE` timed out, `$FF` bad task |
| RTOS_GETSTATE   | `$C015` | USR(5)    | X = task | A = state |
| RTOS_MAXTASKS   | `$C018` | USR(6)    | | A = number of task slots |
| RTOS_FORBID     | `$C01B` | USR(10)   | | |
| RTOS_PERMIT     | `$C01E` | USR(11)   | | (leaves the I flag as it was) |
| RTOS_GETPRI     | `$C021` | USR(12)   | X = task | A = priority |
| RTOS_SETPRI     | `$C024` | USR(12)   | A = priority, X = task | |
| RTOS_GETCOOP    | `$C027` | USR(13)   | X = task | A = co-op |
| RTOS_SETCOOP    | `$C02A` | USR(13)   | A = co-op, X = task | |
| RTOS_GETQUANTUM | `$C02D` | USR(14)   | X = task | A = quantum |
| RTOS_SETQUANTUM | `$C030` | USR(14)   | A = quantum, X = task | |
| RTOS_WAIT       | `$C033` | USR(20)   | A = signal mask | A = signals that woke it, 0 on a timeout |
| RTOS_SIGNAL     | `$C036` | USR(21)   | A = signals, X = task | A = the task's signal set |
| RTOS_SIGNALIRQ  | `$C039` |           | A = signals, X = task | A = the task's signal set. Never switches tasks: for interrupt handlers |
| RTOS_SLEEP      | `$C03C` | USR(22)   | A = jiffies hi, Y = lo | A = 64, or 0 for a yield |
| RTOS_WAITMEM    | `$C03F` | USR(23)   | `$14/$15` = address, `$49` = AND, `$4A` = EOR | A = Y = the match, 0 on a timeout |
| RTOS_TIMEOUT    | `$C042` | ,T | A = jiffies hi, Y = lo | sets the timeout for the next wait |
| RTOS_ENQUEUE    | `$C045` | USR(30)   | `$22/$23` = message, A = length 0-15, X = task | C clear: A = length; C set: not sent |
| RTOS_DEQUEUE    | `$C048` | USR(31)   | `$22/$23` = 15-byte buffer | C clear: A = length; C set: timed out |

The conventions: a task ID goes in X, an 8-bit value in A, a 16-bit value as A = hi, Y = lo, and pointers in the zero-page addresses BASIC itself uses. Results come back in A, and carry set means failure.

Routines that can switch tasks (FORK, ADDTASK, ENDTASK, JOIN, WAIT, SIGNAL, SLEEP, WAITMEM, ENQUEUE, DEQUEUE) must be called with IRQs enabled, and never from an interrupt handler. The comments in `src/rtos/api.asm` give each routine's registers in full.

## Notes

Some parameters are checked and give ?ILLEGAL QUANTITY ERROR when out of range: the USR number (0-31, and the free numbers in between), task IDs (0 to USR(6)-1) for USR(3), USR(12), USR(13), USR(21), USR(30), USR(5) and USR(14), co-op numbers (0-15) and USR(30) message lengths (0-15). Other values, such as priorities and signal masks, are not checked.
Not every possible situation has been tested.

Tested on:
* The VICE emulator (x64sc), PAL and NTSC: the automated test suite in `src/tests` (164 checks) with a 1MB REU, and REU detection with every size from 128KB to 16MB.
* A Commodore 64 Ultimate, at every CPU speed setting up to 64 MHz.

Not yet tested on an original C64 with an original Commodore REU (1700, 1764 or 1750). Reports are welcome.

Requires an REU. Each task uses one 64KB REU bank, up to 16 tasks: a 1MB or larger REU gives 16 tasks, 512KB gives 8, 256KB gives 4 and 128KB gives 2.

I/O isn't protected (see Known limitations). Each task keeps its own output state.
The keyboard is shared: any task can read it, so a program should have only one task reading it at a time.

Each task has its own copy of zero page, the stack, $0200-$03FF, its variables and its strings, except for the jiffy clock and the keyboard (see below). The BASIC program text, screen RAM and memory above $A000 are shared. This has some side effects:

* Don't edit or LOAD the BASIC program while other tasks are running. Program text is shared but each task has its own variable pointers, so changing the program corrupts every other task's variables.
* TI and TI$ are shared by all tasks: one clock that keeps running whichever task is running, and setting TI$ in one task sets it for all.
* The keyboard buffer and the keyboard scan state are shared, so a key goes into one buffer whichever task is running, and the next GET or INPUT in any task reads it.
* The shared bytes are listed in GLOBALS in `src/rtos/reu.asm`: $91 (STOP key), $A0-$A2 (clock), $C5-$C6, $CB, $0277-$0280 (keyboard buffer) and $0289-$0292 (keyboard settings and state).
* A BASIC task is only switched between statements, or while it waits in the KERNAL (INPUT, GET, the READY prompt). In the middle of a statement BASIC can have live data outside the memory a task switch saves, for example while it collects garbage. When a switch is due, the RTOS makes it before the task's next statement, using BASIC's IGONE vector ($0308). Machine-language tasks are switched at once.
* So a long statement delays task switches, even to a higher-priority task, until it ends. Garbage collection can take a second or more with many strings. Avoid BASIC's own WAIT statement, which never ends a statement until its condition is met, so nothing else runs meanwhile: use USR(23) instead.
* For predictable timing, call FRE(0) yourself at a convenient moment in string-heavy tasks: it collects garbage when you choose, and a compacted string space also makes task switches faster. Garbage collection still happens automatically whenever string space runs out, and no task switch happens while it runs.
* A BASIC extension that hooks IGONE should be installed before SYS 49152, so the RTOS chains to it.
* A task switch saves a task's variables (VARTAB-STREND) and strings (FRETOP-MEMSIZ), plus 256 bytes below FRETOP, so that a temporary string BASIC is printing (or using as a file name) when a switch happens survives. Bigger string space means slower task switches.
* WAITM reads its address every jiffy. Avoid registers that change when read, such as the CIA interrupt register at $DC0D.

### Known limitations

* **IRQ vector per task.** The KERNAL vectors ($0314-$0333), the IRQ vector at $0314-$0315 included, are part of each task's saved memory. A program that installs its own IRQ handler while tasks are running (for a raster effect, say) changes the vector only in its own task: it changes back whenever another task runs, so the handler only runs while that task does. Install an IRQ handler before SYS 49152 instead: the RTOS keeps the old vector and chains to it on every IRQ, whichever task is running. The handler must be in memory that is not swapped per task (above a lowered MEMSIZ), and it should wake tasks with SIGNAL_IRQ, not SIGNAL.
* **Round-robin order.** Among tasks of the same priority, the scheduler takes the task that comes next after the running one in task order. When a higher-priority task wakes up and sleeps again often, for example polling with `USR(22),1`, the same lower-priority task gets the CPU every time it sleeps, and other tasks at that priority can starve. Have the higher-priority task wait for a signal or a message instead of polling, or poll less often.
* **Serial bus.** Disk and printer I/O isn't locked. If two tasks use the serial bus at once, a task switch in the middle of a transfer mixes them up. Keep disk and printer I/O in one task, or wrap it in USR(10) and USR(11) (FORBID and PERMIT). Open files are per task too: a file opened in one task can't be used by another.
* **Screen editor.** The screen is shared, but each task keeps its own cursor and screen line links ($D9-$F2). When one task scrolls the screen, the other tasks' line links are out of date, which can upset INPUT and line editing in those tasks. Let one task scroll and use INPUT; other tasks can print at fixed places on the screen (with {home} and cursor moves, or POKE to screen memory).

The border color reflects which current task is running. When no task is ready to run, the border cycles through colors on every pass of the scheduler's idle loop, so idle time shows as stripes in the border.

## Demos

### Joystick Demo

```basic
10 sys 49152
20 t=usr(2)
30 if t<>255 then z=usr(12),t,1:x=usr(13),t,1
40 if t<>255 then 40
50 d=usr(23)56320,31,31-j
60 j=31-peek(56320) and 31
70 printd,j
80 goto 50
```

This code runs the main task as an idle task. A second task waits on the Joystick port 2 to change and displays the state.

Task 0 forks first, then sets the new task's priority and co-op. A new task starts with its parent's settings, so settings made for a slot before the fork would be overwritten.

## Features not planned, but considered:
* Tasks may share BASIC Banks with other tasks
* Multiple run-time defined IPC Queues
* Other features upon request.
