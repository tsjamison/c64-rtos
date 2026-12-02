;========================================================================
; api.asm - the assembly-language API (reached through the jump table)
;
; Register conventions are not uniform yet: GET_* take the task ID in X,
; SET_* and SIGNAL take it in Y, and SLEEP takes its 16-bit value as
; A = hi, Y = lo. See the coding standards review before relying on them.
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
; In:   A = priority, Y = task ID
; Out:  -
; Uses: -
;------------------------------------------------------------------------
SET_PRI         STA PRI0,Y
                RTS

;------------------------------------------------------------------------
; GET_PRI - get a task's priority.
; In:   X = task ID
; Out:  Y = priority
; Uses: Y
;------------------------------------------------------------------------
GET_PRI         LDY PRI0,X
                RTS

;------------------------------------------------------------------------
; SET_COOP - move a task to a co-op, releasing the co-op it was in.
;       A running task takes its new co-op if it is free. If another
;       task holds it, the scheduler switches this one out.
; In:   A = co-op (masked to 0-15), Y = task ID
; Out:  -
; Uses: A X
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
SET_COOP        AND #MXCOOPS-1
                PHP
                SEI
                PHA
                JSR COOP_RELEASE        ; leave the old co-op
                PLA
                STA COOP0,Y
                LDA TASK_STATE0,Y       ; a running task takes its new co-op
                CMP #TS_RUN             ; if it is free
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
;       Not in the jump table yet.
; In:   A = quantum, Y = task ID
; Out:  -
; Uses: -
;------------------------------------------------------------------------
SET_QUANTUM     STA QUANTUM0,Y
                RTS

;------------------------------------------------------------------------
; GET_QUANTUM - get a task's quantum.
;       Not in the jump table yet.
; In:   X = task ID
; Out:  Y = quantum
; Uses: Y
;------------------------------------------------------------------------
GET_QUANTUM     LDY QUANTUM0,X
                RTS

;------------------------------------------------------------------------
; GET_COOP - get a task's co-op.
; In:   X = task ID
; Out:  Y = co-op
; Uses: Y
;------------------------------------------------------------------------
GET_COOP        LDY COOP0,X
                RTS

;------------------------------------------------------------------------
; GET_STATE - get a task's state, as returned by USR(14).
;       TS_COOPTED and TS_PREEMPT are not stored. A READY task reports
;       TS_PREEMPT if it holds its co-op (it was pre-empted while
;       running) or TS_COOPTED if another task holds it.
; In:   X = task ID
; Out:  Y = TS_xxx
; Uses: A Y
;------------------------------------------------------------------------
GET_STATE       LDY TASK_STATE0,X
                CPY #TS_READY
                BNE _done               ; not READY: stored state
                LDY COOP0,X
                LDA COOP_OWNER,Y
                BMI _ready              ; co-op free: plain READY
                TXA
                CMP COOP_OWNER,Y
                BNE _coopted
                LDY #TS_PREEMPT         ; it holds its own co-op
                RTS
_coopted        LDY #TS_COOPTED         ; another task holds it
                RTS
_ready          LDY #TS_READY
_done           RTS

;------------------------------------------------------------------------
; WAIT - sleep until any of the signals in A arrives.
;       Releases the task's co-op. A = 0 yields: the task stays READY
;       and runs again at once, unless another task of equal or higher
;       priority can run. Signals that arrived before the call satisfy
;       it without waiting, but the call still goes through the
;       scheduler, so it yields in the same way.
; In:   A = signal mask (0 = yield)
; Out:  A = the signals in the mask that woke the task (now cleared)
; Uses: A X Y
; Switches tasks: yes
; Note: ends with CLI
;------------------------------------------------------------------------
WAIT            LDY TID
                STA WAIT0,Y
                JSR COOP_RELEASE        ; let the co-op's other tasks run
                LDA WAIT0,Y
                BEQ +
                LDA #TS_WAIT            ; wait/sleep (can select lower priority)
                STA TASK_STATE0,Y
                BNE ++                  ; always taken
+               LDA #TS_READY           ; yield (can't select lower priority)
                STA TASK_STATE0,Y

                ; Going to sleep
+               JSR UM_TS_PROC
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
                CLI
                LDA #$00
                STA WAIT0,Y
                TXA
                RTS

;------------------------------------------------------------------------
; SIGNAL - post signals to a task. If it was waiting for any of them,
;       reschedule at once.
; In:   A = signals, Y = task ID
; Out:  A = the task's signal set after posting
; Uses: A X
; Switches tasks: yes, if the task was waiting for one of the signals
; Note: ends with CLI
;------------------------------------------------------------------------
SIGNAL          SEI                     ; mask IRQs for the read-modify-write
                ORA SIGNAL0,Y
                STA SIGNAL0,Y
                LDA WAIT0,Y
                AND SIGNAL0,Y
                CLI
                BEQ +
                TYA                     ; UM_TS_PROC does not preserve Y,
                PHA                     ; so keep the task ID on our stack
                JSR UM_TS_PROC          ; reschedule
                PLA
                TAY
+               LDA SIGNAL0,Y           ; return the task's signal set
                RTS

;------------------------------------------------------------------------
; SIGNAL_IRQ - post signals to a task without switching: for interrupt
;       handlers, and ML code running with IRQs masked. A task waiting
;       for one of them wakes the next time the scheduler runs, which
;       INT does on every IRQ unless switching is forbidden: the IRQ
;       this is called from, if the handler chains to the KERNAL's, or
;       the next jiffy.
; In:   A = signals, Y = task ID
; Out:  A = the task's signal set after posting
; Uses: A
; Note: leaves the I flag as it was on entry
;------------------------------------------------------------------------
SIGNAL_IRQ      PHP
                SEI                     ; mask IRQs for the read-modify-write
                ORA SIGNAL0,Y
                STA SIGNAL0,Y
                PLP
                RTS

;------------------------------------------------------------------------
; SLEEP - sleep the running task for a number of jiffies.
;       0 jiffies just yields.
; In:   A = jiffies hi, Y = jiffies lo   (note: hi in A, unlike NEW_TASK)
; Out:  A = signals that woke the task (TIMER_SIGNAL, or 0 for a yield)
; Uses: A X Y
; Switches tasks: yes
;------------------------------------------------------------------------
SLEEP           LDX TID
                SEI
                STA SLEEP1,X
                TYA
                STA SLEEP0,X
                ORA SLEEP1,X
                CLI
                BEQ +
                LDA #TIMER_SIGNAL
                BNE ++                  ; always taken
+               LDA #$00                ; 0 jiffies: yield
+               JSR WAIT
                RTS

;------------------------------------------------------------------------
; WAIT_MEMORY - sleep until (PEEK(address) EOR eor) AND and is non-zero,
;       like BASIC's WAIT. INT tests the address every jiffy.
; In:   POKER  ($14/$15) = address
;       ANDMSK ($49)     = AND mask
;       EORMSK ($4A)     = EOR mask
; Out:  Y = (PEEK(address) EOR eor) AND and, as INT found it
;       X = running task ID
;       A = signals that woke the task
; Uses: A X Y
; Switches tasks: yes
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
                LDA #WAITM_SIGNAL
                JSR WAIT

                LDX TID
                LDY WAITM0,X
                RTS

;------------------------------------------------------------------------
; Queues. Each task has its own QSIZE-byte ring buffer in QDATA0, at
; offset task ID * QSIZE. Any task can write to any task's queue; only
; the owner reads it, so only the owner moves QHEAD0 and lowers QLEN0.
;
; A queue holds messages: a length byte (0-15), then that many bytes.
; ENQUEUE writes a whole message or nothing, with FORBID held, so a
; queue with any bytes in it holds at least one whole message, and
; messages never interleave. DEQUEUE reads one whole message.
;
; Every queue wait is for QUEUE_SIGNAL, and every wait is a loop that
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
QINDEX          AND #QSIZE-1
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
;       message, then writes both and sends the owner QUEUE_SIGNAL
;       (rescheduling at once if it was waiting).
;       Not in the jump table yet. Used by USR(11).
; In:   INDEX1 ($22/$23) = address of the message
;       Y = length (0-15), X = task ID of the queue's owner
; Out:  C clear: sent, Y = length
;       C set: not sent, Y = $FF. Happens when the length is over 15,
;       when the queue is the caller's own and lacks room (nobody else
;       would empty it), or when the owner ends while we wait.
; Uses: A X Y
; Switches tasks: yes, while the queue lacks room, and when the owner
;       was waiting
; Note: ends with CLI
;------------------------------------------------------------------------
ENQUEUE         CPY #QMSGMAX+1
                BCS _toolong
                TYA
                LDY TID
                STA NQ_LEN0,Y
                LDA INDEX1+0
                STA NQ_ADRL0,Y
                LDA INDEX1+1
                STA NQ_ADRH0,Y
                TXA
                STA NQ_TO0,Y            ; from now on, the owner signals us
                                        ; when it reads

_loop           JSR FORBID              ; no other writer can get in
                LDX TID
                LDY NQ_TO0,X            ; Y = queue owner
                LDA NQ_LEN0,X
                CLC
                ADC QLEN0,Y             ; fits if QLEN0 + length + 1 <= 16
                CMP #QSIZE
                BCC _write
                JSR PERMIT              ; no room yet

                LDX TID
                LDA NQ_TO0,X
                CMP TID
                BEQ _fail               ; our own queue: nobody would empty it
                TAY
                LDA TASK_STATE0,Y
                BEQ _fail               ; the owner has ended
                LDA #QUEUE_SIGNAL       ; wait for the owner to read. A signal
                JSR WAIT                ; posted already returns at once
                JMP _loop

_write          JSR NQ_WRITE
                JSR PERMIT
                LDX TID
                LDY NQ_TO0,X            ; Y = queue owner
                LDA #NO_TASK
                STA NQ_TO0,X
                LDA #QUEUE_SIGNAL
                JSR SIGNAL
                LDX TID
                LDY NQ_LEN0,X
                CLC
                RTS

_fail           LDX TID
                LDA #NO_TASK
                STA NQ_TO0,X
_toolong        LDY #$FF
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
                STA SCRATCH             ; owner's buffer: owner * QSIZE
                CLC
                LDA QHEAD0,Y
                ADC QLEN0,Y
                AND #QSIZE-1
                ORA SCRATCH
                TAX

                LDA ENQUEUE_L           ; the length byte first
                STA QDATA0,X
                LDY #$00
-               CPY ENQUEUE_L
                BEQ +
                INX                     ; next byte, wrapping inside the
                TXA                     ; owner's buffer
                AND #QSIZE-1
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
; DQ_WAIT - wait until the running task's queue holds a message.
;       Used by DEQUEUE and USR(12).
; In:   -
; Out:  A = length of the next message (0-15)
; Uses: A X Y
; Switches tasks: yes, while the queue is empty
;------------------------------------------------------------------------
DQ_WAIT         LDX TID
                LDA QLEN0,X
                BNE +
                LDA #QUEUE_SIGNAL       ; empty: wait for a writer. A stale
                JSR WAIT                ; signal just brings us back here
                JMP DQ_WAIT
+               LDA QHEAD0,X            ; only we read, so this message
                JSR QINDEX              ; stays put
                LDA QDATA0,X
                RTS

;------------------------------------------------------------------------
; DQ_COPY - read the next message from the running task's queue,
;       which must hold one (see DQ_WAIT). Then sends QUEUE_SIGNAL to
;       the tasks waiting to write to this queue, rescheduling at once
;       if one was waiting.
; In:   INDEX1 ($22/$23) = where to put the message (room for 15 bytes)
; Out:  Y = message length, C clear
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
                STA SCRATCH             ; our buffer: TID * QSIZE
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
                AND #QSIZE-1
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
                AND #QSIZE-1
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
+               CLC
                RTS

;------------------------------------------------------------------------
; DEQUEUE - read the next message from the running task's own queue,
;       waiting until there is one.
;       Not in the jump table yet. USR(12) uses DQ_WAIT and DQ_COPY.
; In:   INDEX1 ($22/$23) = where to put the message (room for 15 bytes)
; Out:  Y = message length (0-15), C clear
;       (with timeouts, C set will mean nothing was read)
; Uses: A X Y
; Switches tasks: yes, while the queue is empty, and when a writer was
;       waiting for room
; Note: ends with CLI
;------------------------------------------------------------------------
DEQUEUE         JSR DQ_WAIT             ; INDEX1 survives the wait: zero
                JMP DQ_COPY             ; page is part of each task's
                                        ; own saved memory

;------------------------------------------------------------------------
; POST_WRITERS - send QUEUE_SIGNAL to every task waiting to write to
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
                LDA #QUEUE_SIGNAL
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
;       priority and co-op, and A = X = 0, Y = $FF. Its stack starts
;       below the caller's current stack, so it has that much less
;       room. When its code ends with RTS, it goes to END_SELF and the
;       task ends. Sharing the caller's co-op, it can't run until the
;       caller waits or yields, or moves it to another co-op.
; In:   A = start address lo, Y = start address hi
; Out:  C clear: Y = the new task's ID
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
; Out:  C clear: Y = the new task's ID in the parent, $FF in the child
;       C set: no free task slot (nothing changed)
; Uses: A X Y
; Note: ends with CLI
;------------------------------------------------------------------------
FORK            LDA #<FORKED
                LDY #>FORKED
                LDX #$01
                                        ; falls through
;------------------------------------------------------------------------
; NEW_TASK - common code for FORK and ADD_TASK: find a free slot, set
;       it up like a new task (no sleep timer, signals, wait mask or
;       queue; the caller's priority, co-op and quantum), push an interrupt frame
;       that starts the new task at the given address, below the
;       caller's own stack, and copy the caller's memory to the new
;       task's REU bank. IRQs are masked from the slot search on.
; In:   A = start address lo, Y = start address hi
;       X = non-zero for FORK, 0 for ADD_TASK (whose frame also returns
;       to END_SELF)
; Out:  as FORK and ADD_TASK
;------------------------------------------------------------------------
NEW_TASK        JSR FORBID
                SEI                     ; INT must not post to the slot
                                        ; while it is being cleared
                STA SCRATCH+0           ; start address
                STY SCRATCH+1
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
                LDA #TS_READY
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
                LDA #NO_TASK            ; not writing to a queue
                STA NQ_TO0,X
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
; (FORKED for FORK), with A = X = 0 and Y = $FF
+               LDA SCRATCH+1
                PHA
                LDA SCRATCH+0
                PHA
                LDA #FAKE_P
                PHA
                LDA #$00                ; A, X, Y
                PHA
                PHA
                LDA #NO_TASK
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
                LDY NTID                ; parent gets the new task's ID. Read
                JSR PERMIT              ; it before the CLI: the scheduler
                CLI                     ; uses NTID. PERMIT keeps the I flag
                CLC
FORKED          RTS                     ; FORK's new task starts here

;------------------------------------------------------------------------
; GET_TID - get the running task's ID.
; In:   -
; Out:  Y = task ID
; Uses: Y
;------------------------------------------------------------------------
GET_TID         LDY TID
                RTS



;------------------------------------------------------------------------
; END_TASK - end a task: free its co-op, mark its slot unused, and
;       tell tasks waiting to send to its queue that it has ended.
;       END_SELF ends the running task; an ADD_TASK task's final RTS
;       goes there, which is the usual way for an ML task to end.
; In:   Y = task ID (END_TASK only)
; Out:  ending the running task: does not return
;       ending another task: C clear
;       C set: Y is not a task ID (nothing changed)
; Uses: A X Y
; Switches tasks: yes
;------------------------------------------------------------------------
END_SELF        LDY TID
END_TASK        CPY MAX_TASKS
                BCC +
                RTS                     ; C set: not a task ID
+               SEI
                JSR COOP_RELEASE        ; free its co-op so its other tasks can run
                LDA #TS_INVALID
                STA TASK_STATE0,Y
                TYA
                TAX
                JSR POST_WRITERS        ; writers to its queue give up
                CLI
                JSR UM_TS_PROC          ; never comes back if the task ended itself
                CLC
                RTS

