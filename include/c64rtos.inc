;========================================================================
; c64rtos.inc - C64 RTOS definitions for machine-language programs
;
; Include this file in programs that call the RTOS. It holds the jump
; table addresses, the constants the calls take and return, and the zero
; page addresses some calls use for their parameters. The RTOS's own
; sources include it too, so it can't drift from the code.
;
; Calling convention (see README.md, "Machine-language API"):
;   task ID           in X
;   8-bit value       in A (priority, co-op, quantum, signals, exit code,
;                     message length)
;   16-bit value      A = hi, Y = lo (jiffies, start address)
;   pointers          in the zero page addresses below
;   result            in A; failure is carry set
;
; Routines that can switch tasks must be called with IRQs enabled, and
; never from an interrupt handler: use RTOS_SIGNALIRQ there.
;========================================================================

;------------------------------------------------------------------------
; Jump table
;
; Entries are 3 bytes apart, starting at $C000, in the order of the BASIC
; USR() table, with the machine-code-only entries beside their BASIC
; relatives. RTOS_INIT stays at $C000 (SYS 49152). From v1.0 on, add new
; entries only at the end, and never reorder or remove one. rtos.asm
; checks that each entry lands on the address given here.
;------------------------------------------------------------------------

RTOS_INIT               = $C000         ; set up the RTOS (SYS 49152)
RTOS_VERSION            = $C003         ; USR(0)
RTOS_GETTID             = $C006         ; USR(1)
RTOS_FORK               = $C009         ; USR(2)
RTOS_ADDTASK            = $C00C         ; machine code only
RTOS_ENDTASK            = $C00F         ; USR(3)
RTOS_JOIN               = $C012         ; USR(4)
RTOS_GETSTATE           = $C015         ; USR(5)
RTOS_MAXTASKS           = $C018         ; USR(6)
RTOS_FORBID             = $C01B         ; USR(10)
RTOS_PERMIT             = $C01E         ; USR(11)
RTOS_GETPRI             = $C021         ; USR(12)
RTOS_SETPRI             = $C024         ; USR(12)
RTOS_GETCOOP            = $C027         ; USR(13)
RTOS_SETCOOP            = $C02A         ; USR(13)
RTOS_GETQUANTUM         = $C02D         ; USR(14)
RTOS_SETQUANTUM         = $C030         ; USR(14)
RTOS_WAIT               = $C033         ; USR(20)
RTOS_SIGNAL             = $C036         ; USR(21)
RTOS_SIGNALIRQ          = $C039         ; machine code only
RTOS_SLEEP              = $C03C         ; USR(22)
RTOS_WAITMEM            = $C03F         ; USR(23)
RTOS_TIMEOUT            = $C042         ; machine code only (BASIC: ,T)
RTOS_ENQUEUE            = $C045         ; USR(30)
RTOS_DEQUEUE            = $C048         ; USR(31)

;------------------------------------------------------------------------
; API version, as RTOS_VERSION and USR(0) return it: major * 100 + minor
;------------------------------------------------------------------------
RTOS_API_VERSION        = 100           ; 1.0

;------------------------------------------------------------------------
; Limits
;------------------------------------------------------------------------
RTOS_MXTASKS            = 16            ; most tasks (one 64KB REU bank each);
                                        ;   RTOS_MAXTASKS gives the number this
                                        ;   REU allows
RTOS_MXCOOPS            = 16            ; co-ops 0-15
RTOS_DEF_QUANTUM        = 4             ; task 0's quantum in jiffies; new tasks
                                        ;   inherit their parent's
RTOS_QSIZE              = 16            ; bytes in each task's message queue
RTOS_QMSGMAX            = RTOS_QSIZE-1  ; longest message, in bytes

;------------------------------------------------------------------------
; Task IDs
;------------------------------------------------------------------------
RTOS_NO_TASK            = $FF           ; RTOS_FORK's result in the new task, and
                                        ;   "no task" wherever a task ID goes

;------------------------------------------------------------------------
; Task states, as RTOS_GETSTATE and USR(5) return them
;------------------------------------------------------------------------
RTOS_TS_INVALID         = 0             ; slot unused: no task, or it has ended
RTOS_TS_RUN             = 2             ; running
RTOS_TS_READY           = 3             ; ready to run
RTOS_TS_WAIT            = 4             ; waiting: signal, sleep, memory, queue
                                        ;   or join
RTOS_TS_COOPTED         = 7             ; ready, but another task holds its co-op
RTOS_TS_PREEMPT         = 8             ; ready, holds its co-op, pre-empted by a
                                        ;   task in another co-op

;------------------------------------------------------------------------
; Signals, for RTOS_WAIT, RTOS_SIGNAL and RTOS_SIGNALIRQ. The four high
; bits are the RTOS's; the four low bits are free for applications.
;------------------------------------------------------------------------
RTOS_JOIN_SIGNAL        = $80           ; a task being joined has ended
RTOS_TIMER_SIGNAL       = $40           ; a sleep or timeout ran out
RTOS_WAITM_SIGNAL       = $20           ; RTOS_WAITMEM's memory matched
RTOS_QUEUE_SIGNAL       = $10           ; a queue changed: check it again
RTOS_APP_SIGNALS        = $0F           ; the four signals for applications:
                                        ;   $01, $02, $04 and $08

;------------------------------------------------------------------------
; Timeouts, for RTOS_TIMEOUT (A = hi, Y = lo) and the BASIC ",T"
;------------------------------------------------------------------------
RTOS_TIMEOUT_NOW        = 0             ; check, yield once, check again
RTOS_TIMEOUT_FOREVER    = $FFFF         ; no timeout: wait for ever

;------------------------------------------------------------------------
; RTOS_JOIN failure codes (carry set, code in A)
;------------------------------------------------------------------------
RTOS_JOIN_TIMEDOUT      = $FE           ; the timeout ran out first
RTOS_JOIN_BADTASK       = $FF           ; X is the caller or not a task ID

;------------------------------------------------------------------------
; Zero page parameters (BASIC's own work areas)
;------------------------------------------------------------------------
RTOS_MSGPTR             = $22           ; RTOS_ENQUEUE: the message;
                                        ;   RTOS_DEQUEUE: a 15-byte buffer (2 bytes)
RTOS_WAITADDR           = $14           ; RTOS_WAITMEM: the address (2 bytes)
RTOS_WAITAND            = $49           ; RTOS_WAITMEM: the AND mask
RTOS_WAITEOR            = $4A           ; RTOS_WAITMEM: the EOR mask
