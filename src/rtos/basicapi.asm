;========================================================================
; Copyright (c) 2026 Tim Jamison
;
; Permission is hereby granted, free of charge, to any person obtaining a copy
; of this software and associated documentation files (the "Software"), to deal
; in the Software without restriction, including without limitation the rights
; to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
; copies of the Software, and to permit persons to whom the Software is
; furnished to do so, subject to the following conditions:
;
; The above copyright notice and this permission notice shall be included in all
; copies or substantial portions of the Software.
;
; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
; OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
; SOFTWARE.
;========================================================================

;========================================================================
; basicapi.asm - the BASIC API: USR(1) to USR(5)
;
; SYS 49152 points the USR() vector at USR_HANDLER. BASIC calls it with
; the USR number in FAC; USR_HANDLER dispatches through USRTBL. Handlers
; read any extra ",a,b" parameters themselves and return a byte result
; in Y through SNGFLT (or a string through PUTNEW).
;========================================================================

;------------------------------------------------------------------------
; BASIC work areas (names from "Mapping the Commodore 64")
;------------------------------------------------------------------------
POKER           = $14           ; 16-bit integer (address for PEEK/POKE/WAIT)
INDEX1          = $22           ; string pointer from LEN1
ANDMSK          = $49           ; BASIC WAIT: AND mask
EORMSK          = $4A           ; BASIC WAIT: EOR mask
DSCTMP          = $61           ; string descriptor from STRSPA (length, address)
FACMO           = $64           ; FAC1 middle-order byte (AYINT result hi)
FACLO           = $65           ; FAC1 low-order byte (AYINT result lo)
CHRGOT          = $79           ; re-read the current BASIC text character

;------------------------------------------------------------------------
; BASIC ROM routines
;------------------------------------------------------------------------
ERROR           = $A437         ; print BASIC error number X and stop
STROUT          = $AB1E         ; print zero-terminated string at A/Y (lo/hi)
FRMEVL          = $AD9E         ; evaluate any expression into FAC
CHKCOM          = $AEFD         ; check for a comma, else ?SYNTAX ERROR
AYINT           = $B1BF         ; FAC to signed 16-bit integer in FACMO/FACLO
FCERR           = $B248         ; ?ILLEGAL QUANTITY ERROR
SNGFLT          = $B3A2         ; return unsigned byte Y as the USR() result
GIVAYF          = $B391         ; return signed integer A (hi) Y (lo) as the result
STRSPA          = $B47D         ; allocate a string of length A, descriptor in DSCTMP
PUTNEW          = $B4CA         ; return the string in DSCTMP as the result
PREAM           = $B761         ; (not used)
LEN1            = $B782         ; string in FAC: length to Y, address to INDEX1
GETNUM          = $B7EB         ; read "address,byte": address to POKER, byte to X
COMBYT          = $B7F1         ; read ",byte" into X
GETADR          = $B7F7         ; FAC to unsigned 16-bit: Y = lo, A = hi, also POKER
LINPRT          = $BDCD         ; print unsigned 16-bit number, A = hi, X = lo
FOUT            = $BDDD         ; (not used)


;------------------------------------------------------------------------
; USR() dispatch table: handler address-1, for an RTS jump. Grouped
; in tens: 0-9 tasks, 10-19 scheduling, 20-29 signals and waiting,
; 30-39 messages. Free numbers go to USR_NONE, so a later version can
; fill one without moving the others. USR(0) stays VERSION for good.
;------------------------------------------------------------------------
USRTBL
; Tasks
                .word USR_VERSION-1     ; USR(0)
                .word USR_GETTID-1      ; USR(1)
                .word USR_FORK-1        ; USR(2)
                .word USR_REMTASK-1     ; USR(3)[,TASK]
                .word USR_JOIN-1        ; USR(4),TASK[,T]
                .word USR_STATE-1       ; USR(5),TASK
                .word USR_MAXTASKS-1    ; USR(6)
                .word USR_NONE-1        ; USR(7)
                .word USR_NONE-1        ; USR(8)
                .word USR_NONE-1        ; USR(9)
; Scheduling
                .word USR_FORBID-1      ; USR(10)
                .word USR_PERMIT-1      ; USR(11)
                .word USR_SETPRI-1      ; USR(12),TASK[,PRI]
                .word USR_SETCOOP-1     ; USR(13),TASK[,COOP]
                .word USR_QUANTUM-1     ; USR(14),TASK[,QUANTUM]
                .word USR_NONE-1        ; USR(15)
                .word USR_NONE-1        ; USR(16)
                .word USR_NONE-1        ; USR(17)
                .word USR_NONE-1        ; USR(18)
                .word USR_NONE-1        ; USR(19)
; Signals and waiting
                .word USR_WAIT-1        ; USR(20),MASK[,T]
                .word USR_SIGNAL-1      ; USR(21),TASK,SIG_SET
                .word USR_SLEEP-1       ; USR(22),JIFFIES
                .word USR_WAITM-1       ; USR(23)ADDR,AND[,EOR[,T]]
                .word USR_NONE-1        ; USR(24)
                .word USR_NONE-1        ; USR(25)
                .word USR_NONE-1        ; USR(26)
                .word USR_NONE-1        ; USR(27)
                .word USR_NONE-1        ; USR(28)
                .word USR_NONE-1        ; USR(29)
; Messages
                .word USR_NQ-1          ; USR(30)STR,TASK[,T]
                .word USR_DQ-1          ; USR(31)[,T]
USRTBL_END

;------------------------------------------------------------------------
; USR_HANDLER - USR() entry point. Range-checks the USR number and
;       jumps to its handler.
; In:   FAC = USR number
; Errors: ?ILLEGAL QUANTITY ERROR if it is not in USRTBL, or is a
;       free number there (USR_NONE)
;------------------------------------------------------------------------
USR_HANDLER     JSR AYINT
                LDA FACMO
                BNE +                   ; 256 or more (or negative)
                LDA FACLO
                CMP #(USRTBL_END-USRTBL)/2
                BCC ++
+
USR_NONE        JMP FCERR               ; ?ILLEGAL QUANTITY ERROR
+               ASL
                TAY
                LDA USRTBL+1,Y
                PHA
                LDA USRTBL+0,Y
                PHA
                RTS


;------------------------------------------------------------------------
; USR(2) - FORK. Returns the new task's ID to the parent, and 255 to
;       the new task (like fork(), which returns 0 to the child: 0 is a
;       valid task ID here). The child starts with the parent's priority and
;       co-op, FORBID level 0, and no sleep timer, signals or wait.
;       Sharing the parent's co-op, it can't run until the parent
;       waits or yields, or moves it to another co-op with USR(13).
; Errors: ?OUT OF MEMORY ERROR if every task slot is in use
; Switches tasks: no (the child runs when the scheduler picks it)
;------------------------------------------------------------------------
USR_FORK
                JSR FORK
                BCS _error
                TAY
                JMP SNGFLT
_error          LDX #ERR_OUT_OF_MEMORY  ; every slot is in use
                JMP ERROR


;------------------------------------------------------------------------
; USR(0) - return the API version: major*100 + minor (100 = 1.0). The
;       v0.9 USR(0) returned the task ID (0-15), so USR(0)<100 means no
;       1.0 API. This number never changes meaning.
;------------------------------------------------------------------------
USR_VERSION     LDY #RTOS_API_VERSION
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(1) - return the running task's ID
;------------------------------------------------------------------------
USR_GETTID      LDY TID
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(10) - FORBID. Returns the new FORBID level.
;------------------------------------------------------------------------
USR_FORBID      JSR FORBID
                LDY TS_ENABLE
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(11) - PERMIT. Returns the new FORBID level (0 = switching allowed).
;------------------------------------------------------------------------
USR_PERMIT      JSR PERMIT
                LDY TS_ENABLE
                JMP SNGFLT

;------------------------------------------------------------------------
; GETTASK - read ",task" into X and check it is a task ID (below
;       MAX_TASKS), so a bad ID can't write past the per-task arrays.
; Out:  X = task ID
; Uses: A X
; Errors: ?ILLEGAL QUANTITY ERROR
;------------------------------------------------------------------------
GETTASK         JSR COMBYT
                CPX MAX_TASKS
                BCC +
                JMP FCERR
+               RTS

;------------------------------------------------------------------------
; USR(6) - return the number of tasks available
;------------------------------------------------------------------------
USR_MAXTASKS    LDY MAX_TASKS
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(5),TASK - return the task's state (TS_xxx)
;------------------------------------------------------------------------
USR_STATE       JSR GETTASK
                JSR GET_STATE
                TAY
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(12),TASK[,PRI] - get or set the task's priority. With ",PRI",
;       sets it; without, leaves it. Either way, returns the priority
;       the task had before the call.
;------------------------------------------------------------------------
USR_SETPRI      JSR GETTASK
                JSR GET_PRI
                TAY                     ; Y = current priority
                JSR CHRGOT              ; (keeps X and Y)
                CMP #','
                BNE _get                ; no ",PRI": just return it
                TYA
                PHA
                TXA                     ; task ID
                PHA
                JSR COMBYT              ; X = new priority
                TXA
                TAY                     ; Y = new priority
                PLA
                TAX                     ; X = task ID
                TYA                     ; A = new priority
                JSR SET_PRI
                PLA
                TAY                     ; Y = old priority
_get            JMP SNGFLT

;------------------------------------------------------------------------
; USR(14),TASK[,QUANTUM] - get or set the task's quantum: the jiffies
;       it may run before a task of equal priority in another co-op can
;       take over. 0 = no time limit (it runs until it waits or yields,
;       or a higher priority pre-empts it). New tasks inherit their
;       parent's; task 0 starts with 4. Returns the quantum before the
;       call.
;------------------------------------------------------------------------
USR_QUANTUM     JSR GETTASK
                JSR GET_QUANTUM
                TAY                     ; Y = current quantum
                JSR CHRGOT              ; (keeps X and Y)
                CMP #','
                BNE _get                ; no ",QUANTUM": just return it
                TYA
                PHA
                TXA                     ; task ID
                PHA
                JSR COMBYT              ; X = new quantum
                TXA
                TAY                     ; Y = new quantum
                PLA
                TAX                     ; X = task ID
                TYA                     ; A = new quantum
                JSR SET_QUANTUM
                PLA
                TAY                     ; Y = old quantum
_get            JMP SNGFLT

;------------------------------------------------------------------------
; USR(13),TASK[,COOP] - get the task's co-op, or move it to another
;       (0-15). With ",COOP", moves it; without, leaves it. Either way,
;       returns the co-op the task was in before the call.
; Errors: ?ILLEGAL QUANTITY ERROR for a co-op above 15
;------------------------------------------------------------------------
USR_SETCOOP     JSR GETTASK
                JSR GET_COOP
                TAY                     ; Y = current co-op
                JSR CHRGOT              ; (keeps X and Y)
                CMP #','
                BNE _get                ; no ",COOP": just return it
                TYA
                PHA
                TXA                     ; task ID
                PHA
                JSR COMBYT              ; X = new co-op
                CPX #RTOS_MXCOOPS
                BCC +
                JMP FCERR               ; ?ILLEGAL QUANTITY: co-ops are 0-15
+               TXA
                TAY                     ; Y = new co-op
                PLA
                TAX                     ; X = task ID
                TYA                     ; A = new co-op
                JSR SET_COOP
                PLA
                TAY                     ; Y = old co-op
_get            JMP SNGFLT

;------------------------------------------------------------------------
; GET_TIMEOUT - read an optional ",T" (0-65535 jiffies) at the end of a
;       USR call and set it with TIMEOUT for the call's wait. Without
;       ",T", or with 65535, the wait has no timeout.
; Uses: A X Y POKER (through GETADR)
; Errors: ?ILLEGAL QUANTITY ERROR if T is not 0-65535
;------------------------------------------------------------------------
GET_TIMEOUT     JSR CHRGOT
                CMP #','
                BEQ +
                LDA #$FF                ; no ",T": $FFFF, for ever
                TAY
                JMP TIMEOUT
+               JSR CHKCOM
                JSR FRMEVL
                JSR GETADR              ; Y = lo, A = hi
                JMP TIMEOUT

;------------------------------------------------------------------------
; USR(20),MASK[,T] - wait for any signal in MASK, for at most T jiffies.
;       Always passes through the scheduler, so it is a yield point
;       even if a signal is already there. Returns the signals in MASK
;       that woke the task, or 0 if T ran out first.
;       Signals: $80 join, $40 timer, $20 memory, $10 queue,
;       $01, $02, $04 and $08 for applications.
; Switches tasks: yes
;------------------------------------------------------------------------
USR_WAIT        JSR COMBYT
                TXA
                PHA                     ; the mask
                JSR GET_TIMEOUT
                PLA
                JSR WAIT
                TAY
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(21),TASK,SIG_SET - post signals to a task. If it was waiting for
;       one of them, the scheduler runs at once. Returns the task's
;       signal set when SIGNAL returns: if the task has run by then, it
;       has already cleared the signals that woke it.
; Switches tasks: yes, if the task was waiting for one of the signals
;------------------------------------------------------------------------
USR_SIGNAL      JSR GETTASK
                TXA
                PHA
                JSR COMBYT              ; X = signals
                TXA
                TAY                     ; Y = signals
                PLA
                TAX                     ; X = task ID
                TYA
                JSR SIGNAL
                TAY
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(22),JIFFIES - sleep for 0-65534 jiffies; 0 yields, and 65535
;       sleeps for ever (only USR(3) ends the task). Returns 64 (the
;       timer signal), or 0 for a yield.
; Switches tasks: yes
;------------------------------------------------------------------------
USR_SLEEP       JSR CHKCOM
                JSR FRMEVL
                JSR GETADR              ; Y = lo, A = hi
                JSR SLEEP
                TAY
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(23)ADDR,AND[,EOR[,T]] - wait until (PEEK(ADDR) EOR EOR) AND AND
;       is non-zero, for at most T jiffies. Returns that value, or 0 if
;       T ran out first.
; Switches tasks: yes
;------------------------------------------------------------------------
USR_WAITM       JSR GETNUM              ; POKER = address, X = AND mask
                LDY TID                 ; straight into the task's tables:
                TXA                     ; GET_TIMEOUT changes POKER, and
                STA ANDMSK0,Y           ; LET keeps its variable in $49/$4A
                LDX #$00                ; EOR mask defaults to 0
                JSR CHRGOT
                CMP #','
                BNE +
                JSR COMBYT              ; X = EOR mask
+               LDY TID
                TXA
                STA EORMSK0,Y
                TYA
                ASL
                TAY
                LDA POKER+0
                STA POKER0+0,Y
                LDA POKER+1
                STA POKER0+1,Y
                JSR GET_TIMEOUT
                JSR WAITM_SET           ; Y = the value, or 0
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(30)STR,TASK[,T] - send STR to TASK's queue as one message. Any
;       task can send to any task. Waits until the queue has room for
;       it, for at most T jiffies.
;       TASK gets RTOS_QUEUE_SIGNAL, and runs at once if it was waiting and
;       its priority allows. STR "" sends an empty message.
;       Returns LEN(STR), or -1 if it was not sent: TASK is the running
;       task and its own queue lacks room, TASK ended while we waited,
;       or T ran out first.
; Errors: ?ILLEGAL QUANTITY ERROR if LEN(STR) is over 15
; Switches tasks: yes, while the queue lacks room, or when TASK was
;       waiting
;------------------------------------------------------------------------
USR_NQ          JSR FRMEVL
                JSR LEN1                ; Y = length, INDEX1 = address
                CPY #RTOS_QMSGMAX+1
                BCC +
                JMP FCERR               ; messages are 0-15 bytes

+               TYA                     ; keep them on our stack: GETTASK's
                PHA                     ; expression evaluation can change
                LDA INDEX1+1            ; INDEX1, and another task can run
                PHA
                LDA INDEX1+0
                PHA

                JSR GETTASK             ; X = task whose queue gets STR
                TXA
                PHA
                JSR GET_TIMEOUT
                PLA
                TAX

                PLA
                STA INDEX1+0
                PLA
                STA INDEX1+1
                PLA                     ; A = length
                JSR ENQUEUE             ; A = length, or $FF
                TAY
                LDA #$00
                BCC +
                LDA #$FF                ; not sent: -1 (Y = $FF too)
+               JMP GIVAYF              ; A/Y = length, or -1

;------------------------------------------------------------------------
; USR(31)[,T] - receive the next message from the running task's own
;       queue as a string, waiting at most T jiffies for one. An empty
;       message returns "", and so does T running out.
; Switches tasks: yes, while the queue is empty, and when a writer was
;       waiting for room
;------------------------------------------------------------------------
USR_DQ          JSR GET_TIMEOUT
                JSR DQ_WAIT             ; A = message length
                BCC +
                LDA #$00                ; timed out: ""
                JSR STRSPA
                JMP _put
+               JSR STRSPA              ; string of exactly that length
                LDA DSCTMP+1            ; only we read our queue, so the
                STA INDEX1+0            ; message is still the next one
                LDA DSCTMP+2
                STA INDEX1+1
                JSR DQ_COPY
_put            ; Drop USR()'s own return address from the stack: it
                ; checks for a numeric result (?TYPE MISMATCH ERROR)
                PLA
                PLA
                JMP PUTNEW              ; return the new string

;------------------------------------------------------------------------
; USR(3)[,TASK] - end TASK, or the running task if no TASK is given.
;       Returns 0 (when it returns at all).
; Switches tasks: yes
;------------------------------------------------------------------------
USR_REMTASK     LDA TID
                PHA                     ; task: the running one by default
                LDA #$00
                PHA                     ; exit code: 0 by default
                JSR CHRGOT
                CMP #','
                BNE _end                ; no ",TASK": end ourselves
                JSR GETTASK             ; X = task
                PLA
                PLA
                TXA
                PHA
                LDA #$00
                PHA
                JSR CHRGOT
                CMP #','
                BNE _end
                JSR COMBYT              ; X = exit code
                PLA
                TXA
                PHA
_end            PLA
                TAY                     ; Y = exit code
                PLA
                TAX                     ; X = task
                TYA
                JSR END_TASK
                LDY #$00
                JMP SNGFLT

;------------------------------------------------------------------------
; USR(4),TASK[,T] - wait until TASK ends, at most T jiffies, and return
;       its exit code (0-255). If TASK's slot is already unused, returns
;       at once without yielding: the code the slot kept, 0 if it never
;       held a task. Returns -1 if T ran out while TASK still ran.
; Errors: ?ILLEGAL QUANTITY ERROR if TASK is the running task (it would
;       wait for ever) or not a task ID
; Switches tasks: yes, while TASK runs
;------------------------------------------------------------------------
USR_JOIN        JSR GETTASK             ; X = task
                CPX TID
                BNE +
                JMP FCERR               ; joining ourselves
+               TXA
                PHA
                JSR GET_TIMEOUT
                PLA
                TAX
                JSR JOIN
                BCC +
                LDA #$FF                ; timed out: -1
                LDY #$FF
                JMP GIVAYF
+               TAY                     ; Y = code
                JMP SNGFLT
