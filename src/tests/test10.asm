;========================================================================
; test10.asm - machine-language part of test 10 (the jump table API).
; Build: 64tass -o release/test10ml src/tests/test10.asm
; test10.bas loads it at $9E00 and calls each entry with SYS. Results go
; to the shared mailbox at $9F00 (mb in the BASIC harness).
;========================================================================
                .include "../../include/c64rtos.inc"
MB              = $9F00

; SYS 40448: FORK. The parent stores the new ID, the child its own ID
; (from GET_TID), then counts in MB+18 forever.
                * = $9E00
fork_t          JSR RTOS_FORK
                BCS _err
                CMP #$FF
                BEQ _child
                STA MB+16               ; parent: the new ID
                LDA #1
                STA MB+17               ; parent got back here
                RTS
_err            LDA #2
                STA MB+17
                RTS
_child          JSR RTOS_GETTID
                STA MB+25               ; child: its own ID
-               INC MB+18
                JMP -

; SYS 40512: ADD_TASK. The task stores A as it starts, counts once and
; ends with RTS.
                * = $9E40
add_t           LDA #>task
                LDY #<task
                JSR RTOS_ADDTASK
                BCS _err
                STA MB+19               ; parent: the new ID
                LDA #1
                STA MB+20
                RTS
_err            LDA #2
                STA MB+20
                RTS
task            STA MB+21               ; A on entry
                INC MB+22
                LDA #77                 ; its exit code
                RTS                     ; to END_SELF: the task ends

; SYS 40576: FORK until there is no free slot
                * = $9E80
full            JSR RTOS_FORK
                BCS _none
                CMP #$FF
                BEQ _child
                INC MB+23               ; one more child
                JMP full
_none           LDA #1
                STA MB+24               ; no free slot reported
                RTS
_child          JMP _child

; SYS 40640: END_TASK on the task in MB+26. MB+27 = carry afterwards
                * = $9EC0
end_t           LDX MB+26
                JSR RTOS_ENDTASK
                LDA #0
                ROL                     ; A = carry
                STA MB+27
                RTS

; SYS 40672: GET_TID from the main task
                * = $9EE0
tid_t           JSR RTOS_GETTID
                STA MB+28
                RTS

; SYS 40680: SIGNAL_IRQ with IRQs masked: signal 1 to the task in MB+29.
; MB+30 = the status register afterwards (I must still be set)
                * = $9EE8
sig_t           LDX MB+29
                SEI
                LDA #1
                JSR RTOS_SIGNALIRQ
                PHP
                PLA
                CLI
                STA MB+30
                RTS
                .cerror * > $9F00, "sig_t runs into the mailbox"

; SYS 40768: VERSION and MAXTASKS into MB+32/33; ENQUEUE "OK" to our
; own queue (MB+34 = carry, MB+35 = Y), then DEQUEUE it to MB+36/37
; (MB+38 = carry, MB+39 = Y = length)
INDEX1          = $22
                * = $9F40
q_t             JSR RTOS_VERSION
                STA MB+32
                JSR RTOS_MAXTASKS
                STA MB+33
                LDA #<msg
                STA INDEX1
                LDA #>msg
                STA INDEX1+1
                JSR RTOS_GETTID
                TAX                     ; X = our own task ID
                LDA #2
                JSR RTOS_ENQUEUE
                STA MB+35               ; (STA keeps the carry)
                LDA #0
                ROL
                STA MB+34
                LDA #<(MB+36)
                STA INDEX1
                LDA #>(MB+36)
                STA INDEX1+1
                JSR RTOS_DEQUEUE
                STA MB+39
                LDA #0
                ROL
                STA MB+38
                RTS
msg             .text "OK"
