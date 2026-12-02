;========================================================================
; test10.asm - machine-language part of test 10 (the jump table API).
; Build: 64tass -o release/test10ml src/tests/test10.asm
; test10.bas loads it at $CE00 and calls each entry with SYS. Results go
; to the shared mailbox at $CF00 (mb in the BASIC harness).
;========================================================================
                .include "../rtos/jumptable.inc"
MB              = $CF00

; SYS 52736: FORK. The parent stores the new ID, the child its own ID
; (from GET_TID), then counts in MB+18 forever.
                * = $CE00
fork_t          JSR RTOS_FORK
                BCS _err
                CPY #$FF
                BEQ _child
                STY MB+16               ; parent: the new ID
                LDA #1
                STA MB+17               ; parent got back here
                RTS
_err            LDA #2
                STA MB+17
                RTS
_child          JSR RTOS_GETTID
                STY MB+25               ; child: its own ID
-               INC MB+18
                JMP -

; SYS 52800: ADD_TASK. The task stores Y as it starts, counts once and
; ends with RTS.
                * = $CE40
add_t           LDA #<task
                LDY #>task
                JSR RTOS_ADDTASK
                BCS _err
                STY MB+19               ; parent: the new ID
                LDA #1
                STA MB+20
                RTS
_err            LDA #2
                STA MB+20
                RTS
task            STY MB+21               ; Y on entry
                INC MB+22
                RTS                     ; to END_SELF: the task ends

; SYS 52864: FORK until there is no free slot
                * = $CE80
full            JSR RTOS_FORK
                BCS _none
                CPY #$FF
                BEQ _child
                INC MB+23               ; one more child
                JMP full
_none           LDA #1
                STA MB+24               ; no free slot reported
                RTS
_child          JMP _child

; SYS 52928: END_TASK on the task in MB+26. MB+27 = carry afterwards
                * = $CEC0
end_t           LDY MB+26
                JSR RTOS_ENDTASK
                LDA #0
                ROL                     ; A = carry
                STA MB+27
                RTS

; SYS 52960: GET_TID from the main task
                * = $CEE0
tid_t           JSR RTOS_GETTID
                STY MB+28
                RTS

; SYS 52968: SIGNAL_IRQ with IRQs masked: signal 1 to the task in MB+29.
; MB+30 = the status register afterwards (I must still be set)
                * = $CEE8
sig_t           LDY MB+29
                SEI
                LDA #1
                JSR RTOS_SIGNALIRQ
                PHP
                PLA
                CLI
                STA MB+30
                RTS
                .cerror * > $CF00, "sig_t runs into the mailbox"
