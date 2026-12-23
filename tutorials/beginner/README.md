# Learn RTOS concepts on the C64, in BASIC

This tutorial takes you from loading the C64 RTOS to three tasks that send each other messages. You need to know a little BASIC: variables, IF, GOTO and PRINT. You don’t need to know anything about multitasking.

## Read this first: flashing colours

**The RTOS makes the screen border flash.** When no task has work to do, the border shows fast moving stripes in every colour. When two busy tasks take turns, it flickers between their colours several times a second.

A very small percentage of people may have a seizure when exposed to flashing lights or patterns, even with no history of epilepsy. If you or any of your relatives have a history of seizures or epilepsy, consult a doctor before running these programs.

**Stop immediately and consult a doctor** if you notice lightheadedness, altered vision, twitching, jerking or shaking, disorientation, confusion or a momentary loss of awareness. Work in a well-lit room, and don’t run the programs when you are drowsy or tired. The full [photosensitive seizure warning](../../photosensitive-seizure-warning.md) has more.

In the VICE emulator you can hide the border completely, and the start command below does that. No step in this tutorial needs you to see the border.

## What you need

- **A Commodore 64 with an REU**, or an emulator that has one. An REU is a RAM Expansion Unit, a cartridge with extra memory. The RTOS keeps each task’s memory there. You need 256KB or more, which gives you 4 tasks.
- **The tutorial disk, `rtos-tutorial.d64`.** It is in this folder, and holds version 1.0 of the RTOS and every program below. The listings are also in [`bas/`](bas/) as text.

To start the VICE emulator with a 512KB REU, no visible border and the disk in drive 8:

```
x64sc -reu -reusize 512 -VICIIborders 3 -8 rtos-tutorial.d64
```

**To stop a program**, hold RUN/STOP and tap RESTORE. RUN/STOP alone can leave other tasks running. In VICE, RUN/STOP is Esc and RESTORE is Page Up.

**Always stop this way before you change a program.** All tasks share one copy of the BASIC listing, so editing it while they run confuses them. If the machine ever behaves oddly, reset it and load again.

## What is an RTOS?

An RTOS is a small program that lets one computer do several jobs at once. The letters stand for *real-time operating system*.

The C64 has one processor, and it does one thing at a time. Suppose you want a clock on screen while you also read the keyboard. In plain BASIC you write one loop that does a bit of each, and every new job makes that loop harder to write.

With an RTOS you write each job as its own simple loop, called a **task**. The RTOS runs one task for a moment, then another. The part that chooses who goes next is the **scheduler**. The switches are quick, so the tasks appear to run together.

*Real-time* means that urgent work gets done in time. You tell the RTOS which tasks matter most, and it runs those first.

## Step 1: Load the RTOS and meet task 0

Type `load"hello",8`, then `run`.

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print
40 print"version";usr(0)
50 print"i am task";usr(1)
60 print"task slots";usr(6)
```

After the RTOS’s own start-up text, you see this with a 512KB REU:

```
version 100
i am task 0
task slots 8
```

**Lines 10 and 20 start every program in this tutorial.** Line 10 loads the RTOS. When a running program uses LOAD, BASIC starts that program again from the top but keeps its variables. The second time through, `z` is 1, so the program carries on to line 20. Line 20 switches the RTOS on.

**You talk to the RTOS through `usr()`.** The number says what you want: `usr(0)` is the version (100 means 1.0), `usr(1)` is the number of the task that asks, and `usr(6)` is how many tasks you can have.

Your program is already a task. It is always number 0.

## Step 2: Make a second task

You make a new task by copying the one that is running. This is called a **fork**. The original is the **parent** and the copy is the **child**. Both carry on from the same line, so each has to find out which one it is.

`t=usr(2)` forks, and gives the two tasks different answers:

- The parent gets the child’s task number.
- The child gets 255.

Load and run `fork1`:

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 t=usr(2)
40 if t=255 then 100
50 print"parent: i made task";t
60 s=usr(5),t
70 print"parent: its state is";s
80 goto 80
100 print:print:print
110 print"child: i am task";usr(1)
120 print"child: my t is";t
130 q=usr(3)
```

```
parent: i made task 1
parent: its state is 7
```

**The child exists, but it never prints anything.** This surprises almost everyone, and it isn’t a bug.

Tasks belong to groups called **co-ops**, short for co-operative. Only one task in a co-op may run until it gives up its turn. A child starts in its parent’s co-op, and line 80 loops for ever without giving up the turn. `usr(5),t` asks for the state of task `t`, and 7 means “ready to run, but another task holds my co-op”.

Now make the parent give way. Stop the program with RUN/STOP and RESTORE, type this line, and run it again:

```
80 q=usr(22),60:goto 80
```

```
parent: i made task 1
parent: its state is 7

child: i am task 1
child: my t is 255
```

`usr(22),60` makes the parent sleep, and while it sleeps the child gets its turn. The finished version is on the disk as `fork2`.

Two more things to notice:

- **The child ends with `usr(3)`,** which means “end this task”. A task that just reaches the end of the program stops at READY but still uses up a task slot.
- **Every `usr()` call needs somewhere to put its answer.** When you don’t care about the answer, use a spare variable, as in `q=usr(3)`.

## Step 3: Sleep

A task that has nothing to do for a while should **sleep**. The RTOS then gives the processor to the other tasks and wakes the sleeper when its time is up.

`usr(22),60` sleeps for 60 **jiffies**. A jiffy is the C64’s clock tick, 1/60 of a second, so 60 jiffies is one second.

Load and run `sleep`:

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 t=usr(2)
50 if t=255 then 200
100 rem parent: once a second
110 n=n+1
120 print chr$(19);"parent";n
130 q=usr(22),60
140 goto 110
200 rem child: four times a second
210 n=n+1
220 print chr$(19):print"child";n
230 q=usr(22),15
240 goto 210
```

Both counters climb, and the child’s climbs almost four times as fast. In one test run they read:

```
parent 128
child 485
```

It isn’t exactly four times, because each trip round the loop is the sleep plus the time to count and print.

`chr$(147)` clears the screen. `chr$(19)` moves the cursor to the top left, so each task keeps writing over its own line.

**Both tasks use a variable called `n`, and they don’t mix.** At the fork, the child gets its own copy of every variable. After that, changing one copy does nothing to the other. The screen is different: all tasks share it.

## Step 4: Co-ops

Sleeping works well as long as every task remembers to do it. Here is what happens when one doesn’t. Load and run `greedy`. It is the last program without the child’s sleep:

```
200 rem child: never sleeps
210 n=n+1
220 print chr$(19):print"child";n
240 goto 210
```

```
parent 1
child 4892
```

The parent counts to 1 and goes to sleep. The child takes the turn and never gives it back, so the parent stays at 1 for ever.

The tasks are in the same co-op, so they have to **co-operate**: each runs until it chooses to wait. To let the RTOS interrupt a task, put the tasks in different co-ops. Being interrupted this way is called **pre-emption**.

`usr(13),t,1` moves task `t` to co-op 1. Stop the program, add this line, and run it again:

```
45 if t<>255 then q=usr(13),t,1
```

```
parent 122
child 5125
```

Now the parent wakes every second, even though the child never sleeps. The finished version is on the disk as `coop`.

Only the parent runs the move, because of `if t<>255`. The parent is the one that knows the child’s number.

**Which should you use?** The same co-op is simpler, because nothing can interrupt your task halfway through a job. Use separate co-ops when a task may be busy for a long time and others must not wait for it.

## Step 5: Priorities

**These programs make the border flicker between black and white several times a second.** Hide the border, or read this step without running them.

When two tasks in different co-ops both want to run, the scheduler compares their **priority**. Every task starts at 0, and a higher number wins. Equal tasks take turns.

Load and run `equal`, where both tasks are always busy:

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 t=usr(2)
50 if t=255 then 200
60 q=usr(13),t,1
100 rem parent: always busy
110 n=n+1
120 print chr$(19);"parent";n
130 goto 110
200 rem child: always busy
210 n=n+1
220 print chr$(19):print"child";n
230 goto 210
```

```
parent 2719
child 2550
```

The two share the time about equally. Now give the child priority 1 with `usr(12),t,1`. Change line 60 and run it again, or load `high`:

```
60 q=usr(12),t,1:q=usr(13),t,1
```

```
child 5247
```

The parent’s line never appears. The child is more important and always busy, so the parent never runs. This is called **starving** a task.

The cure is not a lower priority. An important task should do its work quickly and then sleep. Change the end of the child and run it again, or load `polite`:

```
230 q=usr(22),30
240 goto 210
```

```
parent 4262
child 200
```

The child still runs as soon as it wakes. The parent gets all the time in between.

**The rule to remember:** give a high priority to tasks that are urgent and short, and a low one to tasks that are long and can wait.

## Step 6: Signals

So far tasks only wait for time to pass. Often a task should wait for something to *happen*. A **signal** is one task tapping another on the shoulder.

- `usr(20),3` waits for a signal.
- `usr(21),t,1` sends signal 1 to task `t`.

Each task has four signals for you to use, numbered 1, 2, 4 and 8. To wait for any of several, add them up: 3 means “signal 1 or signal 2”. The answer from `usr(20)` tells you which arrived.

Load and run `signal`, then press A and B:

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147);"press a or b"
40 t=usr(2)
50 if t=255 then 200
100 rem parent: watch the keyboard
110 get k$
120 if k$="a" then q=usr(21),t,1
130 if k$="b" then q=usr(21),t,2
140 q=usr(22),2
150 goto 110
200 rem child: wait for a signal
210 print
220 s=usr(20),3
230 if s and 1 then print"signal 1: a"
240 if s and 2 then print"signal 2: b"
250 goto 220
```

```
press a or b

signal 1: a
signal 2: b
```

The child uses no processor time while it waits.

**A signal is a flag, not a counter.** Run `flag`, which sends signal 1 three times for each press of A:

```
120 if k$="a" then for i=1 to 3:q=usr(21),t,1:next
```

The child still prints one line per press. All three signals arrive before it gets its turn, and it sees only that the flag is up.

**You can also stop waiting after a while.** Add a time in jiffies, and the answer is 0 if no signal came. Run `timeout` to see it:

```
220 s=usr(20),3,300
225 if s=0 then print"nothing for 5 seconds"
```

## Step 7: Messages

A signal says that something happened. A **message** says what. It is a short piece of text, up to 15 characters, sent from one task to another.

- `usr(30)"hello",t` sends a message to task `t`. There is no comma after `usr(30)`.
- `m$=usr(31)` takes the next message sent to *this* task. If there is none, the task waits until one arrives.

Messages wait in line until they are read, in the order they were sent. The line is called a **queue**, and each task has its own. Unlike signals, messages sent one after another all arrive.

In `message`, the parent sends the numbers 1 to 5. The child squares each one and sends it back:

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 p=usr(1)
50 t=usr(2)
60 if t=255 then 200
100 rem parent: ask, then wait
110 for i=1 to 5
120 q=usr(30)str$(i),t
130 a$=usr(31)
140 print i;"squared is";a$
150 next
160 q=usr(30)"stop",t
170 q=usr(4),t
180 print"child has ended"
190 end
200 rem child: answer questions
210 m$=usr(31)
220 if m$="stop" then q=usr(3)
230 v=val(m$)
240 q=usr(30)str$(v*v),p
250 goto 210
```

```
 1 squared is 1
 2 squared is 4
 3 squared is 9
 4 squared is 16
 5 squared is 25
child has ended
```

Three things make this work:

- **The child knows where to send its answers.** Line 40 saves the parent’s number in `p` before the fork, so the child gets a copy.
- **Messages are text.** `str$` turns a number into text and `val` turns it back.
- **The parent asks the child to finish.** It sends `stop`, then `usr(4),t` waits until task `t` has ended.

## Put it together: three tasks

The last program, `project`, has a clock, a keyboard reader and a display. Only the display prints. The other two send it messages.

```text
Clock (task 1)                      Keyboard (task 2)
sleeps for a second                 checks for a key, sleeps
        |                                   |
        | "c" and the seconds               | "k" and the key
        +-----------------+-----------------+
                          |
                          v
                  Display (task 0)
                  waits for a message
                          |
                          v
                       Screen
```

```
10 if z=0 then z=1:load"rtos",8,1
20 sys 49152
30 print chr$(147)
40 d=usr(1)
50 t=usr(2):if t=255 then 200
60 t=usr(2):if t=255 then 300
100 rem display: only this task prints
110 m$=usr(31)
120 k$=left$(m$,1):m$=mid$(m$,2)
130 if k$="c" then print chr$(19);"seconds:";m$
140 if k$="k" then print chr$(19):print"last key: ";m$
150 goto 110
200 rem clock: one message a second
210 n=n+1
220 q=usr(30)"c"+str$(n),d
230 q=usr(22),60
240 goto 210
300 rem keyboard: one message a key
310 get a$
320 if a$<>"" then q=usr(30)"k"+a$,d
330 q=usr(22),2
340 goto 310
```

Run it and press some letter keys:

```
seconds: 191
last key: x
```

**The first letter of each message says what kind it is.** `c` is from the clock and `k` is from the keyboard. The display takes the letter off and prints the rest.

**One task owns the screen.** Two tasks can’t print over each other if only one of them prints. The same idea works for the disk drive, the printer or anything else that tasks share.

**All three stay in one co-op**, because each spends nearly all its time waiting.

The forks happen only in task 0. The clock leaves for line 200 before line 60, so it never forks a task of its own.

### Try it yourself

These are ideas to explore. The disk has no answers for them.

1. Make the clock count in half seconds.
2. Add a fourth task that sends a random number every three seconds, with its own letter.
3. Make the clock start again from 0 when you press R. The keyboard task will need to send the clock a signal or a message.

## If something goes wrong

| What you see | What it means |
| --- | --- |
| `reu required. rtos not installed.` | There is no REU, or it is switched off in your emulator |
| `?out of memory error` on a line with `usr(2)` | Every task slot is in use. `project` needs 3, and a 128KB REU has only 2 |
| `?illegal quantity error` | A wrong `usr()` number or task number, a message over 15 characters, or the RTOS isn’t installed |
| The child never runs | It shares a co-op with a task that never waits. Make that task sleep, or move the child with `usr(13)` |
| A task stops for good | A task with a higher priority never waits |

Two habits avoid most other surprises:

- **Give each `usr()` call its own statement.** Write `s=usr(5),t` and then `if s=7`. In `if usr(5),t=7`, BASIC reads `t=7` as the task number.
- **Don’t use BASIC’s own WAIT.** It stops every task until it finishes. `usr(23)` does the same job and lets the others run.

## The calls you have learned

| Call | What it does |
| --- | --- |
| `usr(0)` | Gives the RTOS version, 100 for 1.0 |
| `usr(1)` | Gives this task’s number |
| `usr(2)` | Forks: the child’s number to the parent, 255 to the child |
| `usr(3)` | Ends this task |
| `usr(4),t` | Waits until task `t` ends |
| `usr(5),t` | Gives the state of task `t` |
| `usr(6)` | Gives the number of task slots |
| `usr(12),t,p` | Sets the priority of task `t` to `p` |
| `usr(13),t,c` | Moves task `t` to co-op `c`, 0 to 15 |
| `usr(20),m,j` | Waits for any signal in `m`, for at most `j` jiffies. Leave out `j` to wait for ever |
| `usr(21),t,s` | Sends signals `s` to task `t` |
| `usr(22),j` | Sleeps for `j` jiffies |
| `usr(30)m$,t` | Sends message `m$` to task `t` |
| `usr(31)` | Waits for this task’s next message |

The [README](../../README.md) that comes with the RTOS describes every call in full, including three you haven’t met: `usr(23)` waits for the joystick or any other memory location, `usr(14)` sets how long equal tasks run before they swap, and `usr(10)` stops task switching for a moment.

## How the programs were tested

All 14 programs ran in the VICE 3.7.1 emulator as a PAL C64 with RTOS 1.0, and the screens shown come from those runs. Your counts will differ. Eight of them, including `project`, also ran on an emulated NTSC C64. They have not been run on a real C64. RESTORE was imitated by jumping to the C64’s own restore routine, not by pressing the key.
