;------------------------------------------------------------------------
; C64 RTOS assembly-language jump table
;
; The one place these addresses are defined. rtos.asm checks that each
; JMP in its table lands on the address given here, and assembly programs
; that call the RTOS include this file instead of copying the addresses.
;
; Entries are 3 bytes apart, starting at $C000, in the order of the BASIC
; USR() table, with the machine-code-only entries beside their BASIC
; relatives. RTOS_INIT stays at $C000 (SYS 49152). From v1.0 on, add new
; entries only at the end, and never reorder or remove one.
;------------------------------------------------------------------------

RTOS_INIT       = $C000           ; set up the RTOS (SYS 49152)
RTOS_VERSION    = $C003           ; USR(0)
RTOS_GETTID     = $C006           ; USR(1)
RTOS_FORK       = $C009           ; USR(2)
RTOS_ADDTASK    = $C00C           ; machine code only
RTOS_ENDTASK    = $C00F           ; USR(3)
RTOS_JOIN       = $C012           ; USR(4)
RTOS_GETSTATE   = $C015           ; USR(5)
RTOS_MAXTASKS   = $C018           ; USR(6)
RTOS_FORBID     = $C01B           ; USR(10)
RTOS_PERMIT     = $C01E           ; USR(11)
RTOS_GETPRI     = $C021           ; USR(12)
RTOS_SETPRI     = $C024           ; USR(12)
RTOS_GETCOOP    = $C027           ; USR(13)
RTOS_SETCOOP    = $C02A           ; USR(13)
RTOS_GETQUANTUM = $C02D           ; USR(14)
RTOS_SETQUANTUM = $C030           ; USR(14)
RTOS_WAIT       = $C033           ; USR(20)
RTOS_SIGNAL     = $C036           ; USR(21)
RTOS_SIGNALIRQ  = $C039           ; machine code only
RTOS_SLEEP      = $C03C           ; USR(22)
RTOS_WAITMEM    = $C03F           ; USR(23)
RTOS_TIMEOUT    = $C042           ; machine code only (BASIC: ,T)
RTOS_ENQUEUE    = $C045           ; USR(30)
RTOS_DEQUEUE    = $C048           ; USR(31)
