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
; api.asm - the assembly-language API (reached through the jump table)
;
; Register conventions (v1.0):
;   task ID           in X
;   8-bit value       in A (priority, co-op, quantum, signals, exit code,
;                     message length)
;   16-bit value      A = hi, Y = lo (jiffies, start address)
;   pointers          in BASIC's zero page: $22/$23 (messages), $14/$15,
;                     $49, $4A (WAIT_MEMORY)
;   result            in A; failure is carry set
;
; Interrupts: a routine marked "Switches tasks" must be called with IRQs
; enabled, and never from an interrupt handler. It may switch tasks
; through UM_TS_PROC, which saves the I flag in the task's frame (so a
; task that called it with IRQs masked would resume masked), and from a
; handler it would switch with the handler's own registers still on the
; stack. "Ends with CLI" means it enables IRQs whatever they were before.
; The others leave the I flag as they found it, so ML code can call them
; with IRQs masked. To wake a task from an interrupt handler, use
; SIGNAL_IRQ.
;========================================================================

;------------------------------------------------------------------------
; FORBID - stop task switching until a matching PERMIT. Nests.
; In:   -
; Out:  -
; Uses: N Z
;------------------------------------------------------------------------
FORBID          INC TS_ENABLE
                RTS

;------------------------------------------------------------------------
; PERMIT - undo one FORBID. Does nothing if the level is already 0.
; In:   -
; Out:  -
; Uses: A
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
PERMIT          PHP
                SEI
                LDA TS_ENABLE
                BEQ +
                DEC TS_ENABLE
+               PLP
                RTS

;------------------------------------------------------------------------
; SET_PRI - set a task's priority. Higher priority runs first.
; In:   A = priority, X = task ID
; Out:  -
; Uses: -
;------------------------------------------------------------------------
SET_PRI         STA PRI0,X
                RTS

;------------------------------------------------------------------------
; GET_PRI - get a task's priority.
; In:   X = task ID
; Out:  A = priority
; Uses: A
;------------------------------------------------------------------------
GET_PRI         LDA PRI0,X
                RTS

;------------------------------------------------------------------------
; SET_COOP - move a task to a co-op, releasing the co-op it was in.
;       A running task takes its new co-op if it is free. If another
;       task holds it, the scheduler switches this one out.
; In:   A = co-op (masked to 0-15), X = task ID
; Out:  -
; Uses: A X Y
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
SET_COOP        AND #RTOS_MXCOOPS-1
                PHP
                SEI
                PHA
                TXA
                TAY                     ; Y = task, for COOP_RELEASE
                JSR COOP_RELEASE        ; leave the old co-op
                PLA
                STA COOP0,Y
                LDA TASK_STATE0,Y       ; a running task takes its new co-op
                CMP #RTOS_TS_RUN        ; if it is free
                BNE +
                LDX COOP0,Y
                LDA COOP_OWNER,X
                BPL +                   ; held by another task
                TYA
                STA COOP_OWNER,X
+               PLP
                RTS

;------------------------------------------------------------------------
; SET_QUANTUM - set a task's quantum: the jiffies it may run before a
;       task of equal priority in another co-op can take over. 0 = no
;       time limit. Takes effect from its next quantum.
; In:   A = quantum, X = task ID
; Out:  -
; Uses: -
;------------------------------------------------------------------------
SET_QUANTUM     STA QUANTUM0,X
                RTS

;------------------------------------------------------------------------
; GET_QUANTUM - get a task's quantum.
; In:   X = task ID
; Out:  A = quantum
; Uses: A
;------------------------------------------------------------------------
GET_QUANTUM     LDA QUANTUM0,X
                RTS

;------------------------------------------------------------------------
; GET_COOP - get a task's co-op.
; In:   X = task ID
; Out:  A = co-op
; Uses: A
;------------------------------------------------------------------------
GET_COOP        LDA COOP0,X
                RTS

;------------------------------------------------------------------------
; GET_STATE - get a task's state, as returned by USR(5).
;       RTOS_TS_COOPTED and RTOS_TS_PREEMPT are not stored. A READY task reports
;       RTOS_TS_PREEMPT if it holds its co-op (it was pre-empted while
;       running) or RTOS_TS_COOPTED if another task holds it.
; In:   X = task ID
; Out:  A = TS_xxx
; Uses: A Y
;------------------------------------------------------------------------
GET_STATE       LDA TASK_STATE0,X
                CMP #RTOS_TS_READY
                BNE _done               ; not READY: stored state
                LDY COOP0,X
                LDA COOP_OWNER,Y
                BMI _ready              ; co-op free: plain READY
                TXA
                CMP COOP_OWNER,Y
                BNE _coopted
                LDA #RTOS_TS_PREEMPT    ; it holds its own co-op
                RTS
_coopted        LDA #RTOS_TS_COOPTED    ; another task holds it
                RTS
_ready          LDA #RTOS_TS_READY
_done           RTS

;------------------------------------------------------------------------
; WAIT - sleep until any of the signals in A arrives, or the timeout
;       set by TIMEOUT runs out (no TIMEOUT: wait for ever).
;       Releases the task's co-op. A = 0 yields: the task stays READY
;       and runs again at once, unless another task of equal or higher
;       priority can run. Signals that arrived before the call satisfy
;       it without waiting, but the call still goes through the
;       scheduler, so it yields in the same way.
; In:   A = signal mask (0 = yield)
; Out:  A = the signals in the mask that woke the task (now cleared);
;       0 if the timeout ran out first
; Uses: A X Y
; Switches tasks: yes
; Note: ends with CLI. Ends the timeout (TIMEOUT_END).
;------------------------------------------------------------------------
WAIT            PHA                     ; the caller's mask
                JSR WAIT_T
                TSX
                AND STACK+1,X           ; only the caller's signals
                TAY
                PLA
                TYA
                JMP TIMEOUT_END         ; (keeps A)

;------------------------------------------------------------------------
; WAIT_T - WAIT's inner part, for routines that wait in a loop: waits
;       for the signals in A or RTOS_TIMER_SIGNAL, and leaves the timeout
;       running, so a wait that wakes for another reason and waits
;       again keeps its deadline. RTOS_TIMER_SIGNAL is only posted while a
;       timeout is set, so with none this waits for A alone.
; In:   A = signal mask (0 = yield)
; Out:  A = the signals that woke the task (now cleared), RTOS_TIMER_SIGNAL
;       included
; Uses: A X Y
; Switches tasks: yes
; Note: ends with CLI
;------------------------------------------------------------------------
WAIT_T          TAX
                BEQ +                   ; 0: just yield
                ORA #RTOS_TIMER_SIGNAL  ; a timeout running out ends it too
+               LDY TID
                STA WAIT0,Y
                SEI                     ; until the state is set: an IRQ here
                                        ; would give the co-op back to this task
                JSR COOP_RELEASE        ; let the co-op's other tasks run
                LDA WAIT0,Y
                BEQ +
                LDA #RTOS_TS_WAIT       ; wait/sleep (can select lower priority)
                STA TASK_STATE0,Y
                BNE ++                  ; always taken
+               LDA #RTOS_TS_READY      ; yield (can't select lower priority)
                STA TASK_STATE0,Y

                ; Going to sleep
+               CLI
                JSR UM_TS_PROC
                ; Waking up
                LDY TID
                SEI                     ; mask IRQs for the read-modify-write
                LDA WAIT0,Y
                AND SIGNAL0,Y
                TAX                     ; X = signals that woke us
                LDA WAIT0,Y
                EOR #$FF
                AND SIGNAL0,Y
                STA SIGNAL0,Y           ; clear them
                LDA #$00                ; and stop waiting, before INT can
                STA WAIT0,Y             ; post another (WAITM): a signal it
                CLI                     ; posted now would be left over
                TXA
                RTS

;------------------------------------------------------------------------
; SIGNAL - post signals to a task. If it was waiting for any of them,
;       reschedule at once.
; In:   A = signals, X = task ID
; Out:  A = the task's signal set after posting
; Uses: A X Y
; Switches tasks: yes, if the task was waiting for one of the signals
; Note: ends with CLI
;------------------------------------------------------------------------
SIGNAL          SEI                     ; mask IRQs for the read-modify-write
                ORA SIGNAL0,X
                STA SIGNAL0,X
                LDA WAIT0,X
                AND SIGNAL0,X
                CLI
                BEQ +
                TXA                     ; UM_TS_PROC does not preserve X,
                PHA                     ; so keep the task ID on our stack
                JSR UM_TS_PROC          ; reschedule
                PLA
                TAX
+               LDA SIGNAL0,X           ; return the task's signal set
                RTS

;------------------------------------------------------------------------
; SIGNAL_IRQ - post signals to a task without switching: for interrupt
;       handlers, and ML code running with IRQs masked. A task waiting
;       for one of them wakes the next time the scheduler runs, which
;       INT does on every IRQ unless switching is forbidden: the IRQ
;       this is called from, if the handler chains to the KERNAL's, or
;       the next jiffy.
; In:   A = signals, X = task ID
; Out:  A = the task's signal set after posting
; Uses: A
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
SIGNAL_IRQ      PHP
                SEI                     ; mask IRQs for the read-modify-write
                ORA SIGNAL0,X
                STA SIGNAL0,X
                PLP
                RTS

;------------------------------------------------------------------------
; SLEEP - sleep the running task for a number of jiffies: a wait for
;       nothing, with a timeout. 0 jiffies just yields. 65535 ($FFFF)
;       sleeps for ever: only END_TASK ends it.
; In:   A = jiffies hi, Y = jiffies lo
; Out:  A = RTOS_TIMER_SIGNAL, or 0 for a yield
; Uses: A X Y
; Switches tasks: yes
; Note: ends with CLI
;------------------------------------------------------------------------
SLEEP           CPY #$00
                BNE +
                TAX
                BEQ ++                  ; 0: yield (A = 0)
+               JSR TIMEOUT
                LDA #RTOS_TIMER_SIGNAL
+               JMP WAIT

;------------------------------------------------------------------------
; TIMEOUT - set a timeout for the running task's next WAIT, SLEEP,
;       WAIT_MEMORY, ENQUEUE or DEQUEUE. Call it just before. That call
;       gives up when the time runs out, after checking once more, and
;       ends the timeout: without TIMEOUT, they wait for ever.
;       Uses the task's sleep counter, which INT counts down, posting
;       RTOS_TIMER_SIGNAL when it runs out.
; In:   A = jiffies hi, Y = jiffies lo (as SLEEP, and as BASIC's GETADR
;       returns them)
;       0      = run out at once: check, yield once, check again
;       $FFFF  = no timeout: wait for ever
; Out:  X = running task ID
; Uses: A X
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
TIMEOUT         PHP
                SEI
                LDX TID
                STA SLEEP1,X
                TYA
                STA SLEEP0,X
                LDA SIGNAL0,X           ; no timer signal left over
                AND #$FF-RTOS_TIMER_SIGNAL
                STA SIGNAL0,X
                LDA SLEEP0,X
                AND SLEEP1,X
                CMP #$FF
                BEQ _never
                LDA SLEEP0,X
                ORA SLEEP1,X
                BNE _done               ; INT counts it down from here
                LDA #RTOS_TIMER_SIGNAL  ; 0: run out already
                ORA SIGNAL0,X
                STA SIGNAL0,X
                BNE _done               ; always taken
_never          LDA #$00
                STA SLEEP0,X
                STA SLEEP1,X
_done           PLP
                RTS

;------------------------------------------------------------------------
; TIMEOUT_END - end the running task's timeout: stop its sleep counter
;       and clear RTOS_TIMER_SIGNAL, so neither is left over for the next
;       wait. Every routine that takes a timeout ends with it.
; In:   -
; Out:  -       (A, Y and the flags as on entry)
; Uses: X
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
TIMEOUT_END     PHA
                PHP
                SEI
                LDX TID
                LDA #$00
                STA SLEEP0,X
                STA SLEEP1,X
                LDA SIGNAL0,X
                AND #$FF-RTOS_TIMER_SIGNAL
                STA SIGNAL0,X
                PLP
                PLA
                RTS

;------------------------------------------------------------------------
; WAIT_MEMORY - sleep until (PEEK(address) EOR eor) AND and is non-zero,
;       like BASIC's WAIT, or the timeout set by TIMEOUT runs out. INT
;       tests the address every jiffy.
; In:   POKER  ($14/$15) = address
;       ANDMSK ($49)     = AND mask
;       EORMSK ($4A)     = EOR mask
; Out:  A = Y = (PEEK(address) EOR eor) AND and, as INT found it; 0 if
;       the timeout ran out first (a match is never 0)
;       X = running task ID
; Uses: A X Y
; Switches tasks: yes
; Note: ends with CLI. Ends the timeout (TIMEOUT_END).
;------------------------------------------------------------------------
WAIT_MEMORY     LDY TID
                LDA ANDMSK
                STA ANDMSK0,Y
                LDA EORMSK
                STA EORMSK0,Y
                TYA
                ASL
                TAY
                LDA POKER+0
                STA POKER0+0,Y
                LDA POKER+1
                STA POKER0+1,Y
                                        ; falls through
;------------------------------------------------------------------------
; WAITM_SET - WAIT_MEMORY with the address and masks already in the
;       running task's POKER0, ANDMSK0 and EORMSK0. USR(23) uses it:
;       BASIC keeps the variable a LET assigns to in $49/$4A, so the
;       masks can't go through ANDMSK and EORMSK there.
; Out:  as WAIT_MEMORY
;------------------------------------------------------------------------
WAITM_SET       LDY TID
                SEI                     ; no result or signal left over
                LDA #$00                ; from an earlier wait
                STA WAITM0,Y
                LDA SIGNAL0,Y
                AND #$FF-RTOS_WAITM_SIGNAL
                STA SIGNAL0,Y
                CLI
                LDA #RTOS_WAITM_SIGNAL
                JSR WAIT

                LDX TID
                LDY WAITM0,X
                BNE +                   ; INT found a match
                TXA                     ; out of time: test the memory once
                ASL                     ; more, as INT does, in case it
                TAY                     ; matches now (with timeout 0, INT
                LDA POKER0+0,Y          ; has had no jiffy to test it)
                STA POKER+0
                LDA POKER0+1,Y
                STA POKER+1
                LDY #$00
                LDA (POKER),Y
                EOR EORMSK0,X
                AND ANDMSK0,X
                TAY                     ; A = Y = the value, or 0
                RTS
+               TYA                     ; A = Y = the value INT found
                RTS

;------------------------------------------------------------------------
; Queues. Each task has its own RTOS_QSIZE-byte ring buffer in QDATA0, at
; offset task ID * RTOS_QSIZE. Any task can write to any task's queue; only
; the owner reads it, so only the owner moves QHEAD0 and lowers QLEN0.
;
; A queue holds messages: a length byte (0-15), then that many bytes.
; ENQUEUE writes a whole message or nothing, with FORBID held, so a
; queue with any bytes in it holds at least one whole message, and
; messages never interleave. DEQUEUE reads one whole message.
;
; Every queue wait is for RTOS_QUEUE_SIGNAL, and every wait is a loop that
; checks the queue again: the signal only means "something changed".
; Writers waiting for room are found through NQ_TO0.
;------------------------------------------------------------------------

;------------------------------------------------------------------------
; QINDEX - index into QDATA0 of a byte in a task's queue.
;       Re-entrant: keeps its scratch byte on the stack.
; In:   A = offset from the start of the task's buffer (masked to 0-15)
;       X = task ID
; Out:  X = index into QDATA0
; Uses: A X
;------------------------------------------------------------------------
QINDEX          AND #RTOS_QSIZE-1
                PHA
                TXA
                ASL
                ASL
                ASL
                ASL
                TSX
                ORA STACK+1,X
                TAX
                PLA
                RTS

;------------------------------------------------------------------------
; ENQUEUE - send a message to a task's queue.
;       Waits until the queue has room for the length byte and the
;       message, then writes both and sends the owner RTOS_QUEUE_SIGNAL
;       (rescheduling at once if it was waiting).
;       Used by USR(30).
; In:   INDEX1 ($22/$23) = address of the message
;       A = length (0-15), X = task ID of the queue's owner
; Out:  C clear: sent, A = length
;       C set: not sent, A = $FF. Happens when the length is over 15,
;       when the queue is the caller's own and lacks room (nobody else
;       would empty it), when the owner ends while we wait, or when the
;       timeout set by TIMEOUT runs out first.
; Uses: A X Y
; Switches tasks: yes, while the queue lacks room, and when the owner
;       was waiting
; Note: ends with CLI. Ends the timeout (TIMEOUT_END).
;------------------------------------------------------------------------
ENQUEUE         CMP #RTOS_QMSGMAX+1
                BCC +
                JMP _toolong
+
                LDY TID
                STA NQ_LEN0,Y
                LDA INDEX1+0
                STA NQ_ADRL0,Y
                LDA INDEX1+1
                STA NQ_ADRH0,Y
                TXA
                STA NQ_TO0,Y            ; from now on, the owner signals us
                                        ; when it reads
                LDA #$00                ; on our stack: non-zero once the
                PHA                     ; timeout has run out

_loop           JSR FORBID              ; no other writer can get in
                LDX TID
                LDY NQ_TO0,X            ; Y = queue owner
                LDA NQ_LEN0,X
                CLC
                ADC QLEN0,Y             ; fits if QLEN0 + length + 1 <= 16
                CMP #RTOS_QSIZE
                BCC _write
                JSR PERMIT              ; no room yet

                LDX TID
                LDA NQ_TO0,X
                CMP TID
                BEQ _fail               ; our own queue: nobody would empty it
                TAY
                LDA TASK_STATE0,Y
                BEQ _fail               ; the owner has ended
                TSX
                LDA STACK+1,X
                BNE _fail               ; out of time, and still no room
                LDA #RTOS_QUEUE_SIGNAL  ; wait for the owner to read. A signal
                JSR WAIT_T              ; posted already returns at once
                AND #RTOS_TIMER_SIGNAL
                BEQ _loop
                TSX                     ; out of time: check once more
                STA STACK+1,X
                JMP _loop

_write          PLA                     ; (FORBID still held)
                JSR TIMEOUT_END
                JSR NQ_WRITE
                JSR PERMIT
                LDX TID
                LDY NQ_TO0,X            ; Y = queue owner
                LDA #RTOS_NO_TASK
                STA NQ_TO0,X
                TYA
                TAX                     ; X = queue owner
                LDA #RTOS_QUEUE_SIGNAL
                JSR SIGNAL
                LDX TID
                LDA NQ_LEN0,X
                CLC
                RTS

_fail           PLA
                LDX TID
                LDA #RTOS_NO_TASK
                STA NQ_TO0,X
_toolong        JSR TIMEOUT_END
                LDA #$FF
                SEC
                RTS

;------------------------------------------------------------------------
; NQ_WRITE - ENQUEUE's inner part: append the length byte and the
;       message to the owner's queue. FORBID is held and the message
;       fits.
; In:   NQ_xxx0 for the running task
; Out:  -
; Uses: A X Y INDEX1 SCRATCH
;------------------------------------------------------------------------
NQ_WRITE        LDX TID
                LDA NQ_LEN0,X
                STA ENQUEUE_L
                LDA NQ_ADRL0,X
                STA INDEX1+0
                LDA NQ_ADRH0,X
                STA INDEX1+1
                LDA NQ_TO0,X
                STA ENQUEUE_T

; X = index of the first free byte: owner * 16 + (head + length) mod 16
                TAY                     ; Y = owner, for QHEAD0/QLEN0
                ASL
                ASL
                ASL
                ASL
                STA SCRATCH        ; owner's buffer: owner * RTOS_QSIZE
                CLC
                LDA QHEAD0,Y
                ADC QLEN0,Y
                AND #RTOS_QSIZE-1
                ORA SCRATCH
                TAX

                LDA ENQUEUE_L           ; the length byte first
                STA QDATA0,X
                LDY #$00
-               CPY ENQUEUE_L
                BEQ +
                INX                     ; next byte, wrapping inside the
                TXA                     ; owner's buffer
                AND #RTOS_QSIZE-1
                ORA SCRATCH
                TAX
                LDA (INDEX1),Y
                STA QDATA0,X
                INY
                BNE -                   ; always taken (Y <= 15)

+               LDX ENQUEUE_T           ; QLEN0 += length + 1
                LDA QLEN0,X
                SEC                     ; +1 for the length byte
                ADC ENQUEUE_L
                STA QLEN0,X
                RTS

;------------------------------------------------------------------------
; DQ_WAIT - wait until the running task's queue holds a message, or
;       the timeout set by TIMEOUT runs out.
;       Used by DEQUEUE and USR(31).
; In:   -
; Out:  C clear: A = length of the next message (0-15)
;       C set: the timeout ran out and the queue is still empty
; Uses: A X Y
; Switches tasks: yes, while the queue is empty
; Note: ends the timeout (TIMEOUT_END)
;------------------------------------------------------------------------
DQ_WAIT         LDA #$00                ; on our stack: non-zero once the
                PHA                     ; timeout has run out
_loop           LDX TID
                LDA QLEN0,X
                BNE _got
                TSX
                LDA STACK+1,X
                BNE _none               ; out of time, and still empty
                LDA #RTOS_QUEUE_SIGNAL  ; empty: wait for a writer. A stale
                JSR WAIT_T              ; signal just brings us back here
                AND #RTOS_TIMER_SIGNAL
                BEQ _loop
                TSX                     ; out of time: check once more
                STA STACK+1,X
                JMP _loop

_got            PLA
                LDA QHEAD0,X            ; only we read, so this message
                JSR QINDEX              ; stays put
                LDA QDATA0,X
                JSR TIMEOUT_END         ; (keeps A)
                CLC
                RTS

_none           PLA
                JSR TIMEOUT_END
                SEC
                RTS

;------------------------------------------------------------------------
; DQ_COPY - read the next message from the running task's queue,
;       which must hold one (see DQ_WAIT). Then sends RTOS_QUEUE_SIGNAL to
;       the tasks waiting to write to this queue, rescheduling at once
;       if one was waiting.
; In:   INDEX1 ($22/$23) = where to put the message (room for 15 bytes)
; Out:  A = Y = message length, C clear
; Uses: A X Y SCRATCH
; Switches tasks: yes, when a writer was waiting for room
; Note: ends with CLI
;------------------------------------------------------------------------
DQ_COPY         JSR FORBID              ; DEQUEUE_L and SCRATCH are shared
                LDX TID
                TXA
                ASL
                ASL
                ASL
                ASL
                STA SCRATCH        ; our buffer: TID * RTOS_QSIZE
                LDA QHEAD0,X            ; (0-15)
                ORA SCRATCH
                TAX                     ; X = index of the length byte
                LDA QDATA0,X
                STA DEQUEUE_L           ; message length
                LDY #$00
-               CPY DEQUEUE_L
                BEQ +
                INX                     ; next byte, wrapping inside our
                TXA                     ; buffer
                AND #RTOS_QSIZE-1
                ORA SCRATCH
                TAX
                LDA QDATA0,X
                STA (INDEX1),Y
                INY
                BNE -                   ; always taken (Y <= 15)

+               LDX TID                 ; take out length byte + message
                LDA QHEAD0,X
                SEC
                ADC DEQUEUE_L
                AND #RTOS_QSIZE-1
                STA QHEAD0,X
                LDA QLEN0,X
                CLC
                SBC DEQUEUE_L
                STA QLEN0,X

                SEI
                JSR POST_WRITERS        ; tell writers there is room
                CLI
                TAX                     ; X = non-zero if one was waiting
                LDY DEQUEUE_L
                JSR PERMIT              ; (keeps X and Y)
                TXA
                BEQ +
                TYA
                JSR UM_TS_PROC          ; let a waiting writer run now
                TAY                     ; (UM_TS_PROC keeps A)
+               TYA                     ; A = Y = length
                CLC
                RTS

;------------------------------------------------------------------------
; DEQUEUE - read the next message from the running task's own queue,
;       waiting until there is one, or the timeout set by TIMEOUT
;       runs out.
;       USR(31) uses DQ_WAIT and DQ_COPY instead.
; In:   INDEX1 ($22/$23) = where to put the message (room for 15 bytes)
; Out:  A = message length (0-15), C clear
;       C set: the timeout ran out first, nothing read, A = $FF
; Uses: A X Y
; Switches tasks: yes, while the queue is empty, and when a writer was
;       waiting for room
; Note: ends with CLI
;------------------------------------------------------------------------
DEQUEUE         JSR DQ_WAIT             ; INDEX1 survives the wait: zero
                BCC +                   ; page is part of each task's
                LDA #$FF                ; own saved memory
                RTS                     ; timed out: C set, nothing read
+               JMP DQ_COPY

;------------------------------------------------------------------------
; POST_WRITERS - send RTOS_QUEUE_SIGNAL to every task waiting to write to
;       a queue. Used when the owner reads, and when it ends (writers
;       then see it has ended and give up).
; In:   X = task ID of the queue's owner; IRQs masked
; Out:  A = non-zero if one of them was waiting for it (Z clear)
; Uses: A QWOKE (X and Y kept)
;------------------------------------------------------------------------
POST_WRITERS    TYA
                PHA
                LDA #$00
                STA QWOKE
                LDY MAX_TASKS
                DEY
-               TXA
                CMP NQ_TO0,Y
                BNE +
                LDA #RTOS_QUEUE_SIGNAL
                ORA SIGNAL0,Y
                STA SIGNAL0,Y
                AND WAIT0,Y
                ORA QWOKE
                STA QWOKE
+               DEY
                BPL -
                PLA
                TAY
                LDA QWOKE
                RTS


;------------------------------------------------------------------------
; ADD_TASK - start a new task at an address.
;       The new task gets a copy of the caller's memory, the caller's
;       priority and co-op, and A = $FF, X = Y = 0. Its stack starts
;       below the caller's current stack, so it has that much less
;       room. When its code ends with RTS, it goes to END_SELF and the
;       task ends. Sharing the caller's co-op, it can't run until the
;       caller waits or yields, or moves it to another co-op.
; In:   A = start address hi, Y = start address lo
; Out:  C clear: A = the new task's ID
;       C set: no free task slot (nothing changed)
; Uses: A X Y
; Note: ends with CLI
;------------------------------------------------------------------------
ADD_TASK        LDX #$00
                BEQ NEW_TASK

;------------------------------------------------------------------------
; FORK - start a copy of the running task, like fork(). Both copies
;       return to the caller: the parent with the new task's ID, the
;       new task with $FF. The new task gets the caller's priority and
;       co-op, so it can't run until the caller waits or yields, or
;       moves it to another co-op.
; In:   -
; Out:  C clear: A = the new task's ID in the parent, $FF in the child
;       C set: no free task slot (nothing changed)
; Uses: A X Y
; Note: ends with CLI
;------------------------------------------------------------------------
FORK            LDA #>FORKED
                LDY #<FORKED
                LDX #$01
                                        ; falls through
;------------------------------------------------------------------------
; NEW_TASK - common code for FORK and ADD_TASK: find a free slot, set
;       it up like a new task (no sleep timer, signals, wait mask or
;       queue; the caller's priority, co-op and quantum), push an interrupt frame
;       that starts the new task at the given address, below the
;       caller's own stack, and copy the caller's memory to the new
;       task's REU bank. IRQs are masked from the slot search on.
; In:   A = start address hi, Y = start address lo
;       X = non-zero for FORK, 0 for ADD_TASK (whose frame also returns
;       to END_SELF)
; Out:  as FORK and ADD_TASK
;------------------------------------------------------------------------
NEW_TASK        JSR FORBID
                SEI                     ; INT must not post to the slot
                                        ; while it is being cleared
                STY SCRATCH+0           ; start address
                STA SCRATCH+1
                STX FORK_FLAG
                LDX TID
-               INX
                CPX MAX_TASKS
                BNE +
                LDX #$00
+               CPX TID
                BNE +
                JSR PERMIT              ; undo the FORBID above
                CLI                     ; and the SEI (PERMIT keeps the I flag)
                SEC                     ; set error flag - no empty slot found
                RTS                     ; return error
+               LDA TASK_STATE0,X
                BNE -
                STX NTID
                LDA #RTOS_TS_READY
                STA TASK_STATE0,X

; Start the new task clean: no sleep timer, signals, wait mask or queue left
; over from the slot's last task, and the parent's priority and co-op.
; Interrupts are off, so INT can't post to the slot meanwhile.
                LDA #$00
                STA SLEEP0,X
                STA SLEEP1,X
                STA SIGNAL0,X
                STA WAIT0,X
                STA QHEAD0,X            ; and an empty queue
                STA QLEN0,X
                LDA #RTOS_NO_TASK       ; not writing to a queue
                STA NQ_TO0,X
                STA JOIN0,X             ; or joining
                LDY TID
                LDA PRI0,Y
                STA PRI0,X
                LDA COOP0,Y
                STA COOP0,X
                LDA QUANTUM0,Y
                STA QUANTUM0,X
                LDA #$01                ; FORBID count 0, plus the 1 the scheduler's
                STA FORBID0,X           ; PERMIT takes off when it first runs the task

; Save the stack pointer
                TSX
                TXA
                LDY TID
                STA SP0,Y

; if addtask, then push endtask for RTS
; and push given address
                LDA FORK_FLAG
                BNE +

                .cerror <END_SELF == 0, "END_SELF-1 crosses a page: push >(END_SELF-1)"
                LDA #>END_SELF
                PHA
                LDA #<END_SELF-1
                PHA

; Push a fake interrupt frame that starts the new task at SCRATCH
; (FORKED for FORK), with A = $FF and X = Y = 0
+               LDA SCRATCH+1
                PHA
                LDA SCRATCH+0
                PHA
                LDA #FAKE_P
                PHA
                LDA #RTOS_NO_TASK       ; A
                PHA
                LDA #$00                ; X, Y
                PHA
                PHA

; Duplicate the current task's memory for the new task
                LDX NTID
                LDA #<_copied
                STA XFER_RET
                LDA #>_copied
                STA XFER_RET+1
                LDY #XFER_SAVE
                JMP XFER_BASIC_XY

_copied         LDY NTID
                TSX
                TXA
                STA SP0,Y

                LDY TID
                LDX SP0,Y
                TXS
                JSR PERMIT              ; (keeps the I flag: still masked)
                LDA NTID                ; parent gets the new task's ID. Read
                CLI                     ; it before the CLI: the scheduler
                CLC                     ; uses NTID
FORKED          RTS                     ; FORK's new task starts here

;------------------------------------------------------------------------
; GET_TID - get the running task's ID.
; In:   -
; Out:  A = task ID
; Uses: A
;------------------------------------------------------------------------
GET_TID         LDA TID
                RTS

;------------------------------------------------------------------------
; GET_VERSION - get the API version: major * 100 + minor (100 = 1.0),
;       the same number as USR(0).
; In:   -
; Out:  A = API version
; Uses: A
;------------------------------------------------------------------------
GET_VERSION     LDA #RTOS_API_VERSION
                RTS

;------------------------------------------------------------------------
; GET_MAXTASKS - get the number of task slots, the same as USR(6):
;       task IDs are 0 to this - 1.
; In:   -
; Out:  A = number of task slots
; Uses: A
;------------------------------------------------------------------------
GET_MAXTASKS    LDA MAX_TASKS
                RTS



;------------------------------------------------------------------------
; END_TASK - end a task with an exit code: free its co-op, mark its
;       slot unused, keep the code for JOIN, hand it to the tasks
;       joining it, and tell tasks waiting to send to its queue that
;       it has ended.
;       END_SELF ends the running task; an ADD_TASK task's final RTS
;       goes there, which is the usual way for an ML task to end, and
;       A at that RTS is its exit code.
; In:   A = exit code, X = task ID (END_TASK only)
; Out:  ending the running task: does not return
;       ending another task, or a slot that is already unused (which
;       changes nothing): C clear
;       C set: X is not a task ID (nothing changed)
; Uses: A X Y
; Switches tasks: yes
;------------------------------------------------------------------------
END_SELF        LDX TID
END_TASK        CPX MAX_TASKS
                BCC +
                RTS                     ; C set: not a task ID
+               SEI
                PHA
                TXA
                TAY                     ; Y = task
                LDA TASK_STATE0,Y
                BNE +
                PLA                     ; already unused: nothing to end
                CLI
                CLC
                RTS
+               PLA
                STA EXIT0,Y             ; keep the exit code for JOIN
                LDA #RTOS_NO_TASK       ; it stops joining
                STA JOIN0,Y
                JSR COOP_RELEASE        ; free its co-op so its other tasks can run
                LDA #RTOS_TS_INVALID
                STA TASK_STATE0,Y

; Hand the exit code to every task joining this one, and wake them.
; Each joiner gets it in its own JCODE0, so FORK can reuse this slot
; before the joiner runs.
                LDX MAX_TASKS
-               DEX
                BMI +
                TYA
                CMP JOIN0,X
                BNE -
                LDA EXIT0,Y
                STA JCODE0,X
                LDA #RTOS_NO_TASK
                STA JOIN0,X
                LDA #RTOS_JOIN_SIGNAL
                ORA SIGNAL0,X
                STA SIGNAL0,X
                BNE -                   ; always taken

+               TYA
                TAX
                JSR POST_WRITERS        ; writers to its queue give up
                CLI
                JSR UM_TS_PROC          ; never comes back if the task ended itself
                CLC
                RTS

;------------------------------------------------------------------------
; JOIN - wait until a task ends, and get its exit code. If its slot is
;       already unused, return at once (no yield) with the code the
;       slot kept: 0 if it never held a task (INITIALIZE clears them).
;       Waits for RTOS_JOIN_SIGNAL, at most as long as the timeout set by
;       TIMEOUT just before.
; In:   X = task ID
; Out:  C clear: the task has ended, A = exit code
;       C set: A = $FE, the timeout ran out first; or A = $FF, X is
;           the caller or not a task ID (nothing waited)
; Uses: A X Y
; Switches tasks: yes, while the task runs
; Note: ends with CLI. Ends the timeout (TIMEOUT_END).
;------------------------------------------------------------------------
JOIN            CPX MAX_TASKS
                BCS _bad
                CPX TID
                BNE +                   ; joining ourselves: for ever
_bad            JSR TIMEOUT_END
                LDA #$FF
                SEC
                RTS

+               TXA
                TAY                     ; Y = task
                LDX TID
                SEI                     ; END_TASK can't run in between
                LDA SIGNAL0,X      ; no RTOS_JOIN_SIGNAL left over
                AND #$FF-RTOS_JOIN_SIGNAL
                STA SIGNAL0,X
                LDA TASK_STATE0,Y
                BNE _join

                CLI                     ; already unused: no wait
                JSR TIMEOUT_END
                LDA EXIT0,Y
                CLC
                RTS

_join           TYA
                STA JOIN0,X             ; END_TASK clears it and posts
                CLI                ; RTOS_JOIN_SIGNAL when the task ends
                LDA #$00                ; on our stack: non-zero once the
                PHA                     ; timeout has run out
_loop           LDX TID
                LDA JOIN0,X
                CMP #RTOS_NO_TASK
                BEQ _ended
                TSX
                LDA STACK+1,X
                BNE _time
                LDA #RTOS_JOIN_SIGNAL
                JSR WAIT_T
                AND #RTOS_TIMER_SIGNAL
                BEQ _loop
                TSX                     ; out of time: check once more
                STA STACK+1,X
                BNE _loop

_time           PLA
                LDX TID
                SEI                     ; stop joining, unless it ended
                LDA JOIN0,X             ; just now
                CMP #RTOS_NO_TASK
                BEQ +
                LDA #RTOS_NO_TASK
                STA JOIN0,X
                CLI
                JSR TIMEOUT_END
                LDA #$FE
                SEC
                RTS
+               CLI
                LDA #$00
                PHA

_ended          PLA
                JSR TIMEOUT_END
                LDX TID
                LDA JCODE0,X
                CLC
                RTS


