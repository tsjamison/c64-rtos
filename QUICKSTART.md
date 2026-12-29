# C64 RTOS quick start

> **Flashing colours.** The border changes colour on every task switch and shows fast-moving stripes when all tasks are idle. `demo1` also flashes the whole background. Read the [photosensitive seizure warning](photosensitive-seizure-warning.md) before you run anything.

You need the [VICE](https://vice-emu.sourceforge.io/) emulator (`x64sc`) and the RTOS disk, `c64-rtos-v1.0-20261224.d64`. Download the disk from the [releases page](https://github.com/tsjamison/c64-rtos/releases) and put it in the project folder. To build assembly programs you also need [64tass](https://sourceforge.net/projects/tass64/).

## 1. Turn on the REU

The RTOS keeps each task in its own 64KB bank of a RAM Expansion Unit (REU). A 512KB REU gives 8 tasks and 1MB gives 16, the maximum.

In VICE, open **Preferences > Settings > Cartridges > RAM Expansion Module**, enable it and set the size to 512KB or more. Or start VICE from a command line in the project folder, which also puts the disk in drive 8:

```
x64sc -reu -reusize 512 -8 c64-rtos-v1.0-20261224.d64
```

## 2. Run a demo

If the disk isn't in drive 8 yet, attach it from VICE's **File** menu. Then type:

```
load"demo2",8
run
```

The demo loads the RTOS itself. You should see eight numbered lines, `0 task` to `7 task`, each with its own changing clock value. Each line is printed by a separate task running the same BASIC program.

If you see `reu required. rtos not installed.`, go back to step 1. To stop, reset the C64 from VICE; do this between programs too.

Next, try `demo4` (needs a joystick in port 2; its border stays mostly still) or `demo` (a live table of all tasks).

### Try this: watch the tasks start

The order in which the lines first appear shows the scheduler at work. It is easier to see with 16 tasks, which need a 1MB REU: set the size to 1024KB in step 1, or use `-reusize 1024`. With 512KB, the demo stops with `?out of memory error in 110`.

Line 0 of `demo2` sets the number of tasks. Load the demo, but before you type `run`, change it:

```
0 n=16
```

The first few lines appear at the top, and the rest fill in downwards in bursts, with the last four together at the end. It takes a few seconds before all 16 are running.

Now reset, load the demo again and make the same change, but also swap line 180 for line 200:

```
180 rem
200 if t=0 then for i=n-1 to 1 step -1:z=usr(13),i,i:next
```

This time lines in the middle and at the bottom appear early, and some near the top are among the last.

Both lines do the same job in a different order. New tasks share task 0's co-op, so they can't run until task 0 moves each one to a co-op of its own with `usr(13)`. Line 180 moves task 1 first, and line 200 moves the highest-numbered task first. A task that has been moved can run at once, so it starts taking turns with task 0 while task 0 is still moving the others. Once every task has its own co-op, they all take equal turns and both versions behave the same.

## 3. Build an assembly program

`examples/twotasks.asm` starts a second task, and each task counts in its own character at the top left of the screen. From the project folder, assemble it and add it to a **copy** of the disk (`c1541` comes with VICE):

```
64tass -o twotasks.prg examples/twotasks.asm
cp c64-rtos-v1.0-20261224.d64 my.d64
c1541 -attach my.d64 -write twotasks.prg twotasks
```

On Windows, use `copy` instead of `cp`. Attach `my.d64`, then type these one at a time:

```
load"rtos",8,1
new
load"twotasks",8,1
new
sys 32768
```

Don't skip `new`: without it, the second load stops with `?out of memory error`. The second character changes every second and the first every five seconds.

Your own program should include `include/c64rtos.inc`, which defines the RTOS addresses and the constants the calls use (task states, signals, RTOS_NO_TASK, timeouts). After `jsr RTOS_FORK`, A holds the new task's ID in the original task and `$FF` in the new one.

## What is in `tools/`

These scripts are for Linux (Ubuntu or Debian); on Windows, install VICE and 64tass yourself.

| Script | Use |
| --- | --- |
| `setup-vice.sh` | Unpacks 64tass and VICE into `~/opt/root/usr/bin`, without root. It doesn't add them to your `PATH` |
| `c64run.py` | Runs a program from `release/` with no window and prints the screen: `python3 tools/c64run.py demo2 --until "7 task"` |
| `maked64.sh` | Builds a disk from every file in the current folder: `cd release`, then `sh ../tools/maked64.sh ../new.d64` |

The [README](README.md) lists every BASIC and assembly call.
