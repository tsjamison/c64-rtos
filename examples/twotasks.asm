;========================================================================
; twotasks.asm - assembly-language example
;
; Load and run (the NEWs reset BASIC's pointers after each ,8,1 load):
;   LOAD"RTOS",8,1 : NEW : LOAD"TWOTASKS",8,1 : NEW : SYS 32768
; (type each command on its own line)
; Task 0 counts at the top-left of the screen every 300 jiffies (5 s);
; task 1 counts in the next character every 60 jiffies (1 s).
; Build:    64tass -o twotasks.prg twotasks.asm
;========================================================================

                .include "../include/c64rtos.inc"

SCREEN          = $0400         ; screen RAM

                .cpu "6502"
                * = $8000       ; SYS 32768

                JSR RTOS_INIT
                JSR RTOS_FORK      ; A = new task's ID, or RTOS_NO_TASK in the new task
                CMP #RTOS_NO_TASK
                BEQ _task1

; Task 0 (and any task other than 1)
-               INC SCREEN
                LDA #>300               ; sleep 300 jiffies (A = hi, Y = lo)
                LDY #<300
                JSR RTOS_SLEEP
                JMP -

; Task 1
_task1
-               INC SCREEN+1
                LDA #>60                ; sleep 60 jiffies
                LDY #<60
                JSR RTOS_SLEEP
                JMP -
