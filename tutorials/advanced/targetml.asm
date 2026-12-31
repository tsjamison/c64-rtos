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
