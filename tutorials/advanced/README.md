# Build with the C64 RTOS: BASIC, assembly and interrupts

This tutorial maps the RTOS ideas you already know to C64 RTOS 1.0, then builds a game with BASIC, assembly and an interrupt handler. It assumes you know tasks, priorities and queues, some BASIC, and enough 6502 to read a listing. If the concepts are new, start with the [beginner tutorial](../beginner/README.md).

## Read this first: flashing colors

**The RTOS makes the screen border flash.** It sets the border to the running task's color at every switch, and shows fast stripes in all colors when no task can run. The project here keeps the stripes away, but its border still flickers while you move the joystick.

A very small percentage of people may have a seizure when exposed to flashing lights or patterns, even with no history of epilepsy. If you or any of your relatives have a history of seizures or epilepsy, consult a doctor before running these programs.

**Stop immediately and consult a doctor** if you notice lightheadedness, altered vision, twitching, jerking or shaking, disorientation, confusion or a momentary loss of awareness. Work in a well-lit room, and don't run the programs when you are drowsy or tired. The full [photosensitive seizure warning](../../photosensitive-seizure-warning.md) has more.

The VICE command below hides the border. Nothing in this tutorial needs it.

## Run the finished project

You need a C64 with a 256KB or larger REU, or the VICE emulator, and `advanced-tutorial.d64`. That disk holds the RTOS and both halves of the game.

```
x64sc -reu -reusize 512 -VICIIborders 3 -joydev2 1 -8 advanced-tutorial.d64
```

Then type `load"target",8` and `run`. Steer the sight with joystick 2 and press fire on the target. You have about 30 seconds. `-joydev2 1` makes the PC's number pad joystick 2.

To stop early, hold RUN/STOP and tap RESTORE. `run` starts it again.

## Concept map

C64 RTOS is a pre-emptive, fixed-priority scheduler with round robin between equals. Three things are unusual: tasks have private memory, new tasks start out co-operative, and there is no mutex or semaphore.

| You know | Here | What to watch for |
| --- | --- | --- |
| Task | Up to 16, IDs 0 to 15. Each needs one 64KB REU bank, so 256KB gives 4 | Task 0 is whatever called `SYS 49152` |
| Task creation | `usr(2)` forks. `RTOS_ADDTASK` starts assembly at an address | The child inherits priority, co-op and quantum |
| Address space | Private: zero page, stack, `$0200-$03FF`, BASIC variables and strings | Shared: program text, screen, I/O, everything above BASIC's memory top |
| Context switch | REU copies the private memory out and in, with interrupts off | Cost grows with the task's variables and strings |
| Priority | 0 to 255, higher wins, default 0 | Nothing raises a priority for you, so a busy high task starves the rest |
| Time slice | Quantum in jiffies (1/60 s), default 4. 0 means no limit | Applies only between equal priorities in different co-ops |
| Critical section | `usr(10)` and `usr(11)`, forbid and permit. They nest | Interrupts still run. Waiting while forbidden lets other tasks in |
| Non-pre-emptive group | Co-op, 0 to 15. Only one member runs until it waits, yields or ends | A new task shares its parent's co-op, so it can't run until the parent waits or moves it |
| Event flags | 8 signal bits per task: 1, 2, 4 and 8 are yours | Wait for any of a set, not all. Flags latch but don't count |
| Queue | One per task, 16 bytes, messages of 0 to 15 bytes | Each message also takes a length byte. Only the owner reads |
| Wait on hardware | `usr(23)` waits for bits at an address | Tested once a jiffy, so short pulses are missed |
| Timeout | Last parameter in BASIC, `RTOS_TIMEOUT` in assembly | 0 polls, 65535 waits for ever |
| Join, exit code | `usr(4)`, `RTOS_JOIN` | The slot keeps the code until it is reused |
| Wake from an interrupt | `RTOS_SIGNALIRQ` | The only task-waking call that is safe in a handler |
| Idle task | None. The scheduler loops and flashes the border | Add your own at priority 0, as the project does |

### What to use instead of a mutex or semaphore

| You want | Use |
| --- | --- |
| Mutex around a device | One task that owns it. Others send it messages |
| Mutex between a few tasks | Put them in one co-op, and don't wait while you hold the resource |
| Very short lock | Forbid and permit. In assembly, `SEI` if an interrupt handler shares the data |
| Binary semaphore | A signal |
| Counting semaphore, one waiter | Empty messages. A queue holds 16 |

**Give any CPU-hungry task a low priority, so that other tasks can run.** This matters most with co-ops, because a busy task can block a co-op it isn't in:

1. Low and High share a co-op. Low is running, so High waits for it to wait or yield. That is normal.
2. Medium, a busy task in another co-op, has a higher priority than Low and pre-empts it.
3. Low still holds the co-op, but can't reach its next wait or yield while Medium runs. High is stuck too, even though its priority is above Medium's.

This is priority inversion. If Medium never waits, High never runs. Setting Medium's priority below Low's fixes it. To spot the problem, check `usr(5)`: Low shows state 8 (TS_PREEMPT) and High shows state 7 (TS_COOPTED).

## Call the RTOS

BASIC calls `usr(number)` with extra values after it. Assembly calls a jump table at `$C000`. Include `include/c64rtos.inc` for the names, and don't copy the addresses.

**Assembly conventions:** task ID in X, 8-bit value in A, 16-bit value with the high byte in A and the low byte in Y. Results come back in A, and carry set means failure.

| Job | BASIC | Assembly | Assembly in and out |
| --- | --- | --- | --- |
| Start the RTOS | `sys 49152` | `RTOS_INIT` `$C000` | |
| API version | `usr(0)` | `RTOS_VERSION` `$C003` | Out A: 100 for 1.0 |
| My task ID | `usr(1)` | `RTOS_GETTID` `$C006` | Out A |
| Fork | `usr(2)` | `RTOS_FORK` `$C009` | Out A: new ID, or `$FF` in the child. Carry: no slot |
| Start assembly task | | `RTOS_ADDTASK` `$C00C` | In A/Y: address. Out A: new ID. Carry: no slot |
| End a task | `usr(3),t,code` | `RTOS_ENDTASK` `$C00F` | In X, A: exit code. Carry: bad ID |
| Join | `usr(4),t,time` | `RTOS_JOIN` `$C012` | In X. Out A: exit code. Carry: A is `$FE` timed out, `$FF` bad task |
| Task state | `usr(5),t` | `RTOS_GETSTATE` `$C015` | In X. Out A |
| Task slots | `usr(6)` | `RTOS_MAXTASKS` `$C018` | Out A |
| Forbid | `usr(10)` | `RTOS_FORBID` `$C01B` | |
| Permit | `usr(11)` | `RTOS_PERMIT` `$C01E` | |
| Get priority | `usr(12),t` | `RTOS_GETPRI` `$C021` | In X. Out A |
| Set priority | `usr(12),t,p` | `RTOS_SETPRI` `$C024` | In X, A |
| Get co-op | `usr(13),t` | `RTOS_GETCOOP` `$C027` | In X. Out A |
| Set co-op | `usr(13),t,c` | `RTOS_SETCOOP` `$C02A` | In X, A |
| Get quantum | `usr(14),t` | `RTOS_GETQUANTUM` `$C02D` | In X. Out A |
| Set quantum | `usr(14),t,q` | `RTOS_SETQUANTUM` `$C030` | In X, A |
| Wait for signals | `usr(20),mask,time` | `RTOS_WAIT` `$C033` | In A: mask, 0 yields. Out A: what came, 0 on timeout |
| Send signals | `usr(21),t,s` | `RTOS_SIGNAL` `$C036` | In X, A |
| Send from a handler | | `RTOS_SIGNALIRQ` `$C039` | In X, A |
| Sleep | `usr(22),time` | `RTOS_SLEEP` `$C03C` | In A/Y: jiffies |
| Wait on memory | `usr(23)addr,and,eor,time` | `RTOS_WAITMEM` `$C03F` | In `$14/$15`: address, `$49`: AND, `$4A`: EOR. Out A: match, 0 on timeout |
| Set a timeout | `,time` | `RTOS_TIMEOUT` `$C042` | In A/Y: jiffies. Call it just before the wait |
| Send a message | `usr(30)m$,t,time` | `RTOS_ENQUEUE` `$C045` | In `$22/$23`: address, A: length, X. Carry: not sent |
| Receive a message | `usr(31),time` | `RTOS_DEQUEUE` `$C048` | In `$22/$23`: 15-byte buffer. Out A: length. Carry: timed out |

In BASIC, `time` is always optional. So are the `code` in `usr(3)` and the `eor` in `usr(23)`, unless a `time` follows it.

**Three rules for assembly callers:**

- Calls that can switch tasks need interrupts on, and never belong in a handler. They are fork, add task, end task, join, wait, signal, sleep, wait on memory, enqueue and dequeue.
- Assume A, X and Y are lost unless the routine's header in `src/rtos/api.asm` says otherwise.
- Put code and shared data above BASIC's memory top. Anything below it may be swapped per task.

For a minimal two-task assembly program, see `examples/twotasks.asm`.

## The project: Target

A target appears, you steer a sight onto it and press fire. BASIC keeps the rules, and assembly does what BASIC is too slow for.

```text
 Joystick 2                                 Clock (BASIC)
     |                                          |
     v                                          | "t" + seconds
 tick, 60 times a second                        |
     |  SIGNAL_IRQ: move, fire                  v
     v                 "F" + position
 Pilot (assembly) -----------------------> Referee (BASIC)
     |            <-----------------------      |
     |                 signal: quit             |
     v                                          v
 sight                                 target, score, time
```

| Task | Written in | Priority | Co-op | Job |
| --- | --- | --- | --- | --- |
| Pilot | Assembly | 2 | its own | Moves the sight, reports shots |
| Referee (task 0) | BASIC | 1 | 0 | Judges shots, moves the target, owns the screen text |
| Clock | BASIC | 1 | 0 | Sends the time once a second |
| Idle | Assembly | 0 | its own | Loops when nothing else can run |

The referee and the clock share a co-op because both spend nearly all their time waiting. Neither can interrupt the other.

### 1. Start in the right order

```
50 ml=8192:sys ml:rem irq handler first
60 sys 49152:rem then the rtos
```

**Install the interrupt handler before the RTOS.** The interrupt vector at `$0314` is in each task's private memory. A handler installed later runs only while the task that installed it does. The RTOS keeps the vector it finds at start-up, and chains to it on every interrupt in every task.

Line 20 lowers BASIC's memory top to `$2000`. That makes room for the assembly at an address all tasks share. It also caps each BASIC task's variables and strings, which keeps switches short.

### 2. Wake a task from the interrupt handler

`tick` runs 60 times a second. It reads the joystick, decides whether anything happened, and ends like this:

```
                JSR RTOS_SIGNALIRQ      ; A = signals, X = task
_out            JMP (OLDVEC)            ; never RTI: let the chain finish
```

- **Use `RTOS_SIGNALIRQ`, not `RTOS_SIGNAL`.** `RTOS_SIGNAL` can switch tasks on the spot, with the handler's registers still on the stack.
- **The pilot usually wakes in the same interrupt.** The RTOS requests a switch before it calls your handler, so the scheduler runs as soon as the KERNAL returns. If the interrupt landed inside a BASIC statement, the switch waits for that statement to end.
- **Keep handler data out of zero page.** The handler runs in whichever task was interrupted, and each task has its own zero page.
- **Let the signal remember the event.** Fire is sent only when the button goes down. If the pilot is busy, the flag stays set until its next wait. Two presses before then count as one.

When the joystick is untouched, `tick` sends nothing and the pilot uses no processor time.

### 3. Add assembly tasks

`start` calls `RTOS_ADDTASK` twice. After each call it sets the new task up, and moves it to its own co-op last:

```
                JSR RTOS_ADDTASK
                BCS _full
                STA PILOT               ; from now on tick signals it
                TAX
                LDA #PRI_PILOT
                JSR RTOS_SETPRI
                TXA
                JMP RTOS_SETCOOP        ; it can run from here on
```

**The shared co-op is a free start gate.** The new task can't run until it leaves its parent's co-op, so there is no race while you set its priority.

`RTOS_ADDTASK` and `RTOS_FORK` both return the new task's ID in A. A task started with `RTOS_ADDTASK` ends when its code returns with `RTS`, and A becomes its exit code.

### 4. Make assembly tasks cheap to switch

A switch copies about 1KB of fixed memory, plus the task's variables and strings. It finds those through BASIC's pointers in the task's own zero page.

An assembly task inherits its parent's pointers, so it would copy variables it never uses. `slim` changes the pointers to say both areas are empty. The task then copies only the fixed part and 256 bytes below the string area.

At one byte per cycle, copying the fixed part out and in takes about 2 milliseconds. A task with BASIC's full 38KB in use would take about 40 milliseconds to copy one way. Those two figures are calculated, not measured.

### 5. Send data with a message

A signal says that fire was pressed. The referee also needs to know where, so `shoot` sends four bytes: `F`, X low, X high and Y. BASIC unpacks them:

```
310 x=asc(mid$(m$,2,1))+256*asc(mid$(m$,3,1)):y=asc(mid$(m$,4,1))
```

`shoot` sets a timeout of 0 first. If the referee's queue is full, the shot is lost and the sight keeps moving.

### 6. Share hardware without a mutex

Each resource has one owner. Only the referee prints, and only the pilot moves sprite 0.

One register has two writers. `$D010` holds the ninth X bit of every sprite, so both tasks read it, change a bit and write it back. Two facts make that safe:

- The pilot has the higher priority, so the referee can't run in the middle of its update.
- The referee does its update in one BASIC statement. The RTOS never switches tasks while the BASIC interpreter is inside a `poke`.

If the two had equal priority, the pilot would need `RTOS_FORBID` and `RTOS_PERMIT` around its update.

### 7. Shut down cleanly

```
610 q=usr(21),p,4:n=usr(4),p
```

BASIC sends the quit signal and joins the pilot. The pilot clears `PILOT`, so `tick` stops signalling a dead task, and returns its shot count as the exit code. Ask a task to stop when it has something to clean up. The idle task has nothing, so `usr(3),i` just ends it.

## Full listings

### `target.bas`

```
10 rem target: rtos project in basic and assembly
20 if peek(56)<>32 then poke 55,0:poke 56,32:clr
30 if z=0 then z=1:load"rtos",8,1
40 if z=1 then z=2:load"targetml",8,1
50 ml=8192:sys ml:rem irq handler first
60 sys 49152:rem then the rtos
70 if usr(6)<4 then print"needs 4 tasks (256k reu)":end
80 v=53248:poke 2040,129:poke 2041,130
90 poke v+39,1:poke v+40,10:poke v+23,0:poke v+29,0:poke v+28,0
100 print chr$(147);"score 0":print"time"
110 q=usr(12),0,1:rem above the idle task
120 me=usr(1):sys ml+3
130 p=peek(ml+6):i=peek(ml+7)
140 c=usr(2):if c=255 then 500
150 gosub 400:poke v+21,3
200 rem ---- referee: one message at a time
210 m$=usr(31):k$=left$(m$,1)
220 if k$="f" then gosub 300
230 if k$<>"t" then 210
240 t=val(mid$(m$,2)):print chr$(19):print"time";str$(t);" "
250 if t>0 then 210
260 goto 600
300 rem ---- a shot: where was the sight?
310 x=asc(mid$(m$,2,1))+256*asc(mid$(m$,3,1)):y=asc(mid$(m$,4,1))
320 if abs(x-tx)>8 or abs(y-ty)>8 then return
330 s=s+1:print chr$(19);"score";s
400 rem ---- new target
410 tx=30+int(rnd(1)*280):ty=70+int(rnd(1)*150)
420 poke v+3,ty:poke v+2,tx and 255
430 poke v+16,(peek(v+16)and 253)or 2*int(tx/256)
440 return
500 rem ---- clock task: same co-op as the referee
510 for n=30 to 0 step -1
520 q=usr(30)"t"+str$(n),me
530 q=usr(22),60:next
540 q=usr(3)
600 rem ---- time is up
610 q=usr(21),p,4:n=usr(4),p
620 q=usr(3),i:poke v+21,0
630 print:print"you hit";s;"with";n;"shots"
```

### `targetml.asm`

```
;========================================================================
; targetml.asm - the machine-code half of TARGET
;
; An interrupt handler, an assembly task that moves the sight, and an
; idle task. target.bas loads this file at $2000 and starts it.
;
; Build:    64tass -o targetml targetml.asm   (in this folder)
;========================================================================
                .include "../../include/c64rtos.inc"

; Application signals: $01, $02, $04 and $08 are free for programs
SIG_MOVE        = $01           ; a direction is held (every jiffy)
SIG_FIRE        = $02           ; fire has just been pressed
SIG_QUIT        = $04           ; from BASIC: finish

PRI_IDLE        = 0
PRI_PILOT       = 2             ; the BASIC tasks run at 1
SPEED           = 2             ; pixels per jiffy

; BASIC's zero page. Every task has its own copy
VARTAB          = $2D           ; start of variables
STREND          = $31           ; end of arrays
FRETOP          = $33           ; bottom of strings
MEMSIZ          = $37           ; top of BASIC memory
GOT             = $FB           ; pilot: the signals that woke it
SHOTS           = $FC           ; pilot: shots fired

CINV            = $0314         ; IRQ vector
SPRITE_PTR      = $07F8
SPRITE_X        = $D000
SPRITE_Y        = $D001
SPRITE_XHI      = $D010         ; bit 8 of X, one bit per sprite
SPRITE_ON       = $D015
JOY2            = $DC00         ; joystick port 2, 0 = pressed
KERNAL_IRQ      = $EA31         ; the KERNAL's own IRQ handler

                .cpu "6502"
                * = $2000
;------------------------------------------------------------------------
; What BASIC uses: two entry points, then two bytes to PEEK
;------------------------------------------------------------------------
                JMP hook                ; SYS 8192: before SYS 49152
                JMP start               ; SYS 8195: after SYS 49152
PILOT           .byte RTOS_NO_TASK      ; PEEK(8198): pilot's task ID
IDLE            .byte RTOS_NO_TASK      ; PEEK(8199): idle task's ID

; Shared by the handler and the tasks. It can't be in zero page: the
; handler runs in whichever task was interrupted.
JOY             .byte 0                 ; joystick now, 1 = pressed
WASUP           .byte 0                 ; handler: bits up last jiffy
SIGS            .byte 0                 ; handler: signals to send
REFEREE         .byte 0                 ; task that gets the shots
XLO             .byte 172               ; the sight's position
XHI             .byte 0
YPOS            .byte 140
OLDVEC          .word KERNAL_IRQ        ; the handler we chain to
MSG             .fill 4                 ; "F", X lo, X hi, Y

                * = $2040               ; sprite block 129: the sight
                .byte $00,$18,$00, $00,$18,$00, $00,$18,$00
                .byte $00,$7E,$00, $01,$99,$80, $03,$18,$C0
                .byte $06,$18,$60, $04,$00,$20, $0C,$00,$30
                .byte $08,$00,$10, $FF,$18,$FF, $08,$00,$10
                .byte $0C,$00,$30, $04,$00,$20, $06,$18,$60
                .byte $03,$18,$C0, $01,$99,$80, $00,$7E,$00
                .byte $00,$18,$00, $00,$18,$00, $00,$18,$00
                * = $2080               ; sprite block 130: the target
                .fill 15, 0
                .byte $00,$3C,$00, $00,$FF,$00, $01,$FF,$80
                .byte $01,$FF,$80, $03,$FF,$C0, $03,$FF,$C0
                .byte $03,$FF,$C0, $01,$FF,$80, $01,$FF,$80
                .byte $00,$FF,$00, $00,$3C,$00
                .fill 15, 0

                * = $20C0
;------------------------------------------------------------------------
; hook - put our handler in the IRQ vector. Call it before RTOS_INIT,
;       which keeps the vector it finds and chains to it on every IRQ.
;       If the vector isn't the KERNAL's, the RTOS is already running
;       from the last RUN, and we are already in its chain.
;------------------------------------------------------------------------
hook            PHP
                SEI
                LDA CINV
                CMP #<KERNAL_IRQ
                BNE _done
                LDA CINV+1
                CMP #>KERNAL_IRQ
                BNE _done
                LDA #<tick
                STA CINV
                LDA #>tick
                STA CINV+1
_done           PLP
                RTS

;------------------------------------------------------------------------
; tick - the interrupt handler. Reads the joystick 60 times a second
;       and wakes the pilot only when there is something to do. The
;       KERNAL has saved A, X and Y, and restores them at the end.
;------------------------------------------------------------------------
tick            LDX PILOT
                BMI _out                ; no pilot to wake
                LDA JOY
                EOR #$FF
                STA WASUP
                LDA JOY2
                EOR #$FF
                AND #$1F
                STA JOY
                AND WASUP               ; down now, up last time
                AND #$10                ; fire
                LSR
                LSR
                LSR                     ; $10 -> SIG_FIRE
                STA SIGS
                LDA JOY
                AND #$0F                ; any direction?
                BEQ +
                LDA #SIG_MOVE
+               ORA SIGS
                BEQ _out                ; nothing happened
                JSR RTOS_SIGNALIRQ      ; A = signals, X = task
_out            JMP (OLDVEC)            ; never RTI: let the chain finish

;------------------------------------------------------------------------
; start - add the idle task and the pilot. The caller is the referee.
;       A new task is in its parent's co-op, so it can't run until we
;       have set it up and moved it to a co-op of its own.
;------------------------------------------------------------------------
start           JSR RTOS_GETTID
                STA REFEREE
                LDA #>idle_task
                LDY #<idle_task
                JSR RTOS_ADDTASK        ; A = new task, or carry set
                BCS _full
                STA IDLE
                TAX                     ; X = task for the next calls
                LDA #PRI_IDLE
                JSR RTOS_SETPRI         ; (keeps X)
                TXA                     ; co-op number = task ID
                JSR RTOS_SETCOOP

                LDA #>pilot_task
                LDY #<pilot_task
                JSR RTOS_ADDTASK
                BCS _full
                STA PILOT               ; from now on tick signals it
                TAX
                LDA #PRI_PILOT
                JSR RTOS_SETPRI
                TXA
                JMP RTOS_SETCOOP        ; it can run from here on
_full           RTS                     ; BASIC sees 255 in PILOT or IDLE

;------------------------------------------------------------------------
; slim - make this task cheap to switch. A switch copies the running
;       task's BASIC variables and strings, found through its own zero
;       page. We have none, so make both areas empty. MEMSIZ stays, so
;       BASIC still works if RESTORE stops the program in this task.
;------------------------------------------------------------------------
slim            PHP
                SEI                     ; no switch while they disagree
                LDA VARTAB+0            ; no variables
                STA STREND+0
                LDA VARTAB+1
                STA STREND+1
                LDA MEMSIZ+0            ; no strings
                STA FRETOP+0
                LDA MEMSIZ+1
                STA FRETOP+1
                PLP
                RTS

;------------------------------------------------------------------------
; idle_task - runs when nothing else can, so the RTOS never enters its
;       own idle loop, which flashes the border
;------------------------------------------------------------------------
idle_task       JSR slim
-               JMP -

;------------------------------------------------------------------------
; pilot_task - waits for the handler, moves the sight, reports shots.
;       Ends when BASIC sends SIG_QUIT. Exit code = shots fired.
;------------------------------------------------------------------------
pilot_task      JSR slim
                LDA #0
                STA SHOTS
                JSR show
_loop           LDA #SIG_MOVE|SIG_FIRE|SIG_QUIT
                JSR RTOS_WAIT           ; A = the signals that came
                STA GOT
                AND #SIG_QUIT
                BNE _quit
                LDA GOT
                AND #SIG_FIRE
                BEQ +
                JSR shoot
+               LDA GOT
                AND #SIG_MOVE
                BEQ _loop
                JSR move
                JSR show
                JMP _loop

_quit           LDA #RTOS_NO_TASK
                STA PILOT               ; tick stops signalling us
                LDA SHOTS
                RTS                     ; A = exit code for USR(4)

;------------------------------------------------------------------------
; shoot - send the sight's position to the referee
;------------------------------------------------------------------------
shoot           INC SHOTS
                LDA #'F'                ; PETSCII "f" in BASIC
                STA MSG+0
                LDA XLO
                STA MSG+1
                LDA XHI
                STA MSG+2
                LDA YPOS
                STA MSG+3
                LDA #<MSG
                STA RTOS_MSGPTR+0
                LDA #>MSG
                STA RTOS_MSGPTR+1
                LDA #0                  ; timeout 0: if the queue is full,
                TAY                     ; lose the shot, don't stop the
                JSR RTOS_TIMEOUT        ; sight
                LDA #4                  ; length
                LDX REFEREE
                JMP RTOS_ENQUEUE

;------------------------------------------------------------------------
; move - move the position by the joystick, X 24-320 and Y 50-229
;------------------------------------------------------------------------
move            LDA JOY
                LSR
                BCC +                   ; up
                LDX YPOS
                CPX #50+SPEED
                BCC +
                DEX
                DEX
                STX YPOS
+               LSR
                BCC +                   ; down
                LDX YPOS
                CPX #230-SPEED
                BCS +
                INX
                INX
                STX YPOS
+               LSR
                BCC _right              ; left
                TAY                     ; keep the other bits
                LDA XHI
                BNE _dec
                LDA XLO
                CMP #24+SPEED
                BCC _tya
_dec            SEC
                LDA XLO
                SBC #SPEED
                STA XLO
                BCS _tya
                DEC XHI
_tya            TYA
_right          LSR
                BCC _done               ; right
                LDA XHI
                BEQ _inc
                LDA XLO
                CMP #<(321-SPEED)
                BCS _done
_inc            CLC
                LDA XLO
                ADC #SPEED
                STA XLO
                BCC _done
                INC XHI
_done           RTS

;------------------------------------------------------------------------
; show - copy the position to sprite 0
;------------------------------------------------------------------------
show            LDA XLO
                STA SPRITE_X
                LDA YPOS
                STA SPRITE_Y
                LDA SPRITE_XHI          ; the referee writes bit 1 of this
                AND #$FE                ; register, but can't run between
                ORA XHI                 ; these lines: its priority is
                STA SPRITE_XHI          ; lower than ours
                RTS
```

### Build it

You need 64tass, and Python 3 for the BASIC converter that comes with the RTOS source. Put both files in `tutorials/advanced/`, then run this there:

```
64tass -o targetml targetml.asm
python3 ../../src/tests/bas2prg.py target.bas target
```

Copy `advanced-tutorial.d64` to `my.d64`, then replace the two programs on the copy. `c1541` comes with VICE:

```
c1541 -attach my.d64 -delete target -delete targetml -write target target -write targetml targetml
```

## Traps

- **More interrupts mean shorter sleeps.** The RTOS counts sleeps, timeouts and quanta on every interrupt, not only the 60 Hz one. If you add a raster interrupt, everything timed runs fast.
- **Forbid doesn't stop your handler.** If a handler and a task change the same byte, use `SEI` and `CLI` around the task's change.
- **Sprite data must be in shared memory.** The usual spot at `$0340` is private, so it is swapped at every switch. The project uses `$2040`.
- **Give each `usr()` call its own statement.** In `if usr(5),t=7`, BASIC reads `t=7` as the task number.
- **Don't use BASIC's `wait`.** It is one long statement, so no other task runs until it finishes. Use `usr(23)`.
- **One task at a time on the serial bus.** Give the disk drive and printer to a single task.

## Things to try

These are untested ideas, so expect to experiment.

1. Add a CPU meter. Count loops in the idle task, and have a BASIC task print the count each second.
2. Read the VIC's sprite collision register in `tick`, and signal the pilot when the sight touches the target.
3. Set the pilot's priority to 1 and its quantum to 1. Watch what happens to the sight while BASIC is busy.

## What was tested

Target ran in VICE 3.7.1 with RTOS 1.0, as a PAL C64 with 256KB and 1MB REUs and as an NTSC C64 with 512KB. A script moved the joystick, and scored 27 to 28 hits in each game. Stopping mid-game and running again also worked, as did the refusal to start with only 128KB.

Not tested:

- A real C64, or a person playing with a real joystick.
- The real RESTORE key. The test jumped to the C64's own restore routine instead.
- Steering with the PC's number pad. The game starts with the VICE command above, but the script set the joystick directly.

The priority inversion example and its fix also ran in VICE, as PAL and NTSC. The descriptions of other calls the game doesn't use come from reading the 1.0 source. I didn't run them for this tutorial.
