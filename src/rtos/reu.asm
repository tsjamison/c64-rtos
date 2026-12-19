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
; reu.asm - RAM Expansion Unit: size detection and task memory transfer
; REU programming: https://codebase64.net/doku.php?id=base:reu_programming
;========================================================================

REU_STATUS      = $DF00         ; read to clear end-of-transfer flags
REU_COMMAND     = $DF01         ; B0 C64->REU, B1 C64<-REU, B2 C64<->REU, B3 C64==REU
REU_C64BASE     = $DF02         ; C64 address, 16 bits
REU_REUBASE     = $DF04         ; REU address, 24 bits (third byte = bank)
REU_TRANSLEN    = $DF07         ; transfer length, 16 bits
REU_IRQMASK     = $DF09         ; interrupt mask (unnecessary)
REU_CONTROL     = $DF0A         ; address control: $00 or $3F = both addresses count up

; REU_COMMAND values: execute at once, autoload the address registers
; afterwards, no wait for a write to $FF00
XFER_SAVE       = $B0           ; C64 -> REU
XFER_LOAD       = $B1           ; C64 <- REU
XFER_SWAP       = $B2           ; C64 <-> REU

;------------------------------------------------------------------------
; REU_SIZE - detect the REU and count its 64KB banks.
;       REUs come in powers of two (2 banks for 128KB up to 256 for
;       16MB). Past the last bank, a bank number either wraps onto
;       bank 0 (the bank register ignores the bits above the size), or
;       reaches no memory at all (the 1764: its 256KB decode as 512KB,
;       and banks 4-7 don't keep what is written to them). Puts 0 in
;       byte 0 of bank 0, then the bank number into byte 0 of banks 1,
;       2, 4 ... 128 in turn: the first that doesn't read back, or that
;       changes bank 0, is the size. Then puts every byte it changed
;       back, last bank first, so the REU's contents are kept. 28
;       one-byte transfers at most.
; In:   -
; Out:  A = banks hi, X = banks lo (A/X = 0 if there is no REU)
;       SIZEH/SIZEL = the same
; Uses: A X Y
;------------------------------------------------------------------------
REU_SIZE
; An REU is present if its address registers keep the values written to
; them: 2-5 into $DF02-$DF05, all written before any is read back
                LDX #5
-               TXA
                STA REU_STATUS,X
                DEX
                CPX #2
                BCS -
                LDX #5
-               TXA
                CMP REU_STATUS,X
                BNE _none
                DEX
                CPX #2
                BCS -

; Every transfer is one byte between REU_BYTE and byte 0 of a bank
                LDA #0
                STA SIZEH
                STA SIZEL
                STA REU_REUBASE+0
                STA REU_REUBASE+1
                STA REU_TRANSLEN+1
                STA REU_CONTROL         ; both addresses count up
                LDA #1
                STA REU_TRANSLEN+0
                LDA #<REU_BYTE
                STA REU_C64BASE+0
                LDA #>REU_BYTE
                STA REU_C64BASE+1

; Keep bank 0's byte, and put 0 there
                LDX #0                  ; bank 0
                LDY #0                  ; REU_SAVE index
                JSR _keep               ; and REU_BYTE = 0 written
                INX                     ; bank 1 first

; Bank X = 1, 2, 4 ... 128: keep its byte and write X there. If it
; doesn't read back as X, or bank 0 has changed (bank X is bank 0
; again), the REU has X banks
-               INY
                JSR _keep
                TXA
                PHA
                LDX #0
                LDA #XFER_LOAD
                JSR _xfer               ; REU_BYTE = bank 0's byte
                PLA
                TAX
                LDA REU_BYTE
                BNE _found              ; bank X wrapped onto bank 0
                LDA #XFER_LOAD          ; read bank X back. Read bank 0
                JSR _xfer               ; first: a bank with no memory
                CPX REU_BYTE            ; can return the last byte the REU
                BNE _found              ; moved, here 0, not X
                TXA
                ASL
                TAX
                BNE -                   ; 128 * 2 = 0: all 256 banks
                INC SIZEH               ; 256 banks (SIZEL stays 0)
                LDX #$80                ; the last bank probed
                BNE +                   ; always taken
_found          STX SIZEL
+

; Put the kept bytes back: bank X, X / 2 ... 1, then bank 0
-               LDA REU_SAVE,Y
                STA REU_BYTE
                LDA #XFER_SAVE
                JSR _xfer
                TXA
                LSR
                TAX                     ; next bank down (1 / 2 = 0)
                DEY
                BPL -
                LDX SIZEL
                LDA SIZEH
                RTS

_none           LDA #0                  ; no REU
                TAX
                RTS

; Keep byte 0 of bank X in REU_SAVE,Y, then write X there
_keep           LDA #XFER_LOAD
                JSR _xfer
                LDA REU_BYTE
                STA REU_SAVE,Y
                STX REU_BYTE
                LDA #XFER_SAVE
                                        ; falls through
; One transfer of byte 0 of bank X: A = XFER_LOAD or XFER_SAVE
_xfer           STX REU_REUBASE+2
                STA REU_COMMAND
                RTS


; @todo Identify global memory that shouldn't be affected by SAVE/LOAD,
; such as the time and the cursor position


;------------------------------------------------------------------------
; GLOBALS - the parts of $0002-$03FF that all tasks share. Every other
;       byte there is private to a task and swapped with it; these are
;       never copied, so they stay in C64 RAM for everyone. Each entry
;       is (first, last) address. Keep them sorted, not overlapping,
;       and out of the stack page: the assembler checks.
;------------------------------------------------------------------------
; Jiffy clock and keyboard: the KERNAL IRQ updates these in whichever
; task is running, so they only make sense shared. Which task reads the
; keyboard at any time is up to the program.
GLOBALS         := []
GLOBALS         ..= [($0091,$0091)]   ; STKEY: STOP key flag, set by the IRQ
GLOBALS         ..= [($00A0,$00A2)]   ; TIME: jiffy clock (TI, TI$)
GLOBALS         ..= [($00C5,$00C6)]   ; LSTX last key, NDX keys in the buffer
GLOBALS         ..= [($00CB,$00CB)]   ; SFDX key now pressed
GLOBALS         ..= [($0277,$0280)]   ; KEYD: keyboard buffer
GLOBALS         ..= [($0289,$0292)]   ; XMAX buffer size, RPTFLG, KOUNT, DELAY,
                                      ; SHFLAG, LSTSHF, KEYLOG, MODE, AUTODN

;------------------------------------------------------------------------
; PRIV - the private pieces of $0002-$03FF: the gaps between GLOBALS,
;       made by the assembler. One entry per REU transfer:
;       start (2 bytes), length (2 bytes).
;------------------------------------------------------------------------
PRIV
_next           := $0002
                .for _g in GLOBALS
                .cerror _g[0] < _next, "GLOBALS: not sorted, overlapping or below $0002"
                .cerror _g[1] < _g[0], "GLOBALS: last address before first"
                .cerror _g[1] >= $0100 && _g[0] <= $01FF, "GLOBALS: the stack page must stay private"
                .cerror _g[1] > $03FF, "GLOBALS: past $03FF"
                .if _g[0] > _next
                .word _next, _g[0] - _next
                .endif
_next           := _g[1] + 1
                .next
                .if _next <= $03FF
                .word _next, $0400 - _next
                .endif
PRIV_SIZE       = * - PRIV
                .cerror PRIV_SIZE > 252, "GLOBALS: too many pieces for an 8-bit index"

STR_MARGIN      = 256           ; bytes below FRETOP also saved: one freed
                                ; temporary string of up to 255 bytes. BASIC
                                ; frees only the lowest string, so it is
                                ; directly below FRETOP (test15 checks this)

;------------------------------------------------------------------------
; XFER_BASIC_XY - save or load a task's private memory to or from its
;       REU bank, at the same addresses in the bank:
;         $0002-$03FF    zero page, stack and KERNAL work area, except
;                        the GLOBALS (one transfer per PRIV entry)
;         VARTAB-STREND  BASIC variables and arrays
;         FRETOP-MEMSIZ  BASIC strings, plus up to STR_MARGIN bytes below
;                        FRETOP (not below STREND)
;       Enter with JMP, not JSR: it continues at the address in
;       XFER_RET, because a load replaces the stack page.
; In:   X = bank (task ID), Y = XFER_SAVE or XFER_LOAD
;       XFER_RET = where to continue
; Uses: A X
; Note: UM_TS and USR_FORK call it with IRQs masked. NEW_TASK saves
;       with IRQs on (FORBID held), which is safe: INT puts back
;       everything it changes in zero page.
;------------------------------------------------------------------------
XFER_BASIC_XY
                LDA REU_STATUS          ; clear any old status

                LDA #$3F
                STA REU_CONTROL
                LDA #$1F
                STA REU_IRQMASK
                STX REU_REUBASE+2       ; bank (autoload keeps it)

; Transfer the private pieces of $0002-$03FF
                LDX #0
-               LDA PRIV+0,X            ; start, same address in the bank
                STA REU_C64BASE+0
                STA REU_REUBASE+0
                LDA PRIV+1,X
                STA REU_C64BASE+1
                STA REU_REUBASE+1
                LDA PRIV+2,X            ; length
                STA REU_TRANSLEN+0
                LDA PRIV+3,X
                STA REU_TRANSLEN+1
                STY REU_COMMAND
                INX
                INX
                INX
                INX
                CPX #PRIV_SIZE
                BNE -

; Transfer VARTAB-STREND, if not empty
                LDA VARTAB+0
                STA REU_C64BASE+0
                STA REU_REUBASE+0
                LDA VARTAB+1
                STA REU_C64BASE+1
                STA REU_REUBASE+1
                SEC
                LDA STREND+0
                SBC VARTAB+0
                STA REU_TRANSLEN+0
                LDA STREND+1
                SBC VARTAB+1
                STA REU_TRANSLEN+1
                BNE +
                LDA REU_TRANSLEN+0
                BEQ _strings
+               STY REU_COMMAND

; Strings: from STR_MARGIN below FRETOP (but not below STREND) up to
; MEMSIZ. Tasks are switched only between BASIC statements, but BASIC
; can call the KERNAL while it still needs a freed temporary string
; (just below FRETOP), where a switch can happen: PRINT sends it one
; character at a time, and OPEN, LOAD and SAVE pass a computed file
; name. Only one such string is in use at a time. The margin keeps it.
_strings        LDA FRETOP+0
                SEC
                SBC #<STR_MARGIN
                TAX
                LDA FRETOP+1
                SBC #>STR_MARGIN
                BCC _low                ; wrapped below $0000
                CMP STREND+1
                BCC _low
                BNE _ok
                CPX STREND+0
                BCS _ok
_low            LDX STREND+0
                LDA STREND+1
_ok             STX XFER_START+0
                STA XFER_START+1
                STX REU_C64BASE+0
                STX REU_REUBASE+0
                STA REU_C64BASE+1
                STA REU_REUBASE+1
                SEC
                LDA MEMSIZ+0
                SBC XFER_START+0
                STA REU_TRANSLEN+0
                LDA MEMSIZ+1
                SBC XFER_START+1
                STA REU_TRANSLEN+1
                BNE +
                LDA REU_TRANSLEN+0
                BEQ _done
+               STY REU_COMMAND

_done           LDA REU_STATUS          ; clear the end-of-transfer flag
                JMP (XFER_RET)
