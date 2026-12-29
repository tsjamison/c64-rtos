;========================================================================
; test12.asm - machine-language part of test 12 (quantum).
; Build: 64tass -o release/test12ml src/tests/test12.asm
; Two busy tasks, started with ADD_TASK, count each time they take over
; from the other. A BASIC loop is too slow to see every switch: one
; pass takes about a jiffy.
;========================================================================
                .include "../../include/c64rtos.inc"
MB              = $9F00
LAST            = MB+10                 ; the task that ran last (1 or 2)
COUNT_A         = MB+11                 ; takeovers by task A
COUNT_B         = MB+12                 ; takeovers by task B

; SYS 40448: start task A, its ID in MB+16
                * = $9E00
add_a           LDA #>busy_a
                LDY #<busy_a
                JSR RTOS_ADDTASK
                STA MB+16
                RTS

; SYS 40464: start task B, its ID in MB+17
                * = $9E10
add_b           LDA #>busy_b
                LDY #<busy_b
                JSR RTOS_ADDTASK
                STA MB+17
                RTS

busy_a          LDA LAST
                CMP #1
                BEQ busy_a
                LDA #1
                STA LAST
                INC COUNT_A
                JMP busy_a

busy_b          LDA LAST
                CMP #2
                BEQ busy_b
                LDA #2
                STA LAST
                INC COUNT_B
                JMP busy_b
