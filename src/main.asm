; ==============================================================================
; ROCKBOT 2600 - 32K, F4 bankswitching, NTSC
;   bank 0  main loop and game logic
;   bank 1  gameplay kernel, playfield row tables, sprites
;   bank 2  title / weapon-get / ending screens
;   bank 3  SaveKey
;   bank 4  title music
;   bank 5  free
;   bank 6  rooms, stages 5-8
;   bank 7  rooms, stages 1-4
; ==============================================================================
    processor 6502
    include "vcs.inc"
    include "ram.inc"

; ---- states
ST_TITLE    = 0
ST_PLAY     = 1
ST_GET      = 2
ST_END      = 3

; ---- buttons / pressed bits
BTN_FIRE    = $01
BTN_SWAP    = $02       ; SELECT or the second controller's button
BTN_RESET   = $04
BTN_JUMP    = $08       ; Genesis pad C
BTN_UP      = $10
BTN_DOWN    = $20
BTN_LEFT    = $40
BTN_RIGHT   = $80

P_AIR       = 0
P_GROUND    = 1
P_LADDER    = 2

MAX_HP      = 8
BOSS_HP     = 16
COL_ENERGY  = $1A       ; player energy bar: yellow
COL_BOSS    = $0E       ; boss bar: white
COL_LOST    = $42       ; lost part of both: red

; ---- every bank carries this block at $FFE0
RESET       = $FFE0
FARCALL     = $FFE6     ; X = bank, farVec = routine (ends with RTS)
FARJMP      = $FFF0

    MAC BANK
        org {1} * $1000
        rorg $F000
    ENDM

    MAC STUB
        org {1} * $1000 + $FE0
        rorg $FFE0
        lda $FFF4
        jmp ColdStart
        lda $FFF4,x
        jsr FARJMP
        lda $FFF4
        rts
        jmp (farVec)
        org {1} * $1000 + $FFC
        rorg $FFFC
        .word RESET, RESET
    ENDM

    MAC FAR             ; FAR bank, routine
        lda #<{2}
        sta farVec
        lda #>{2}
        sta farVec+1
        ldx #{1}
        jsr FARCALL
    ENDM

    seg code
    include "bank0.asm"
    STUB 0
    include "bank1.asm"
    STUB 1
    include "bank2.asm"
    STUB 2
    include "bank3.asm"
    STUB 3
    include "bank4.asm"
    STUB 4
    BANK 5
    STUB 5

; ---- rooms. Both room banks hold the same loader with their own tables.
    MAC LOADER
        ldx idx             ; room index inside this bank
        lda RoomLo{1},x
        sta tmp
        lda RoomHi{1},x
        sta tmp2
        ldy #0
        lda (tmp),y
        sta ladderX
        iny
        lda (tmp),y
        sta px
        iny
        lda (tmp),y
        sta py
        ldx #0
.enemies
        iny
        lda (tmp),y
        sta enRec,x
        inx
        cpx #9
        bne .enemies
        ldx #0
.rows
        iny
        lda (tmp),y
        sta RowIds,x
        inx
        cpx #22
        bne .rows
        ldx #0
.open
        iny
        lda (tmp),y
        sta openIds,x
        inx
        cpx #4
        bne .open
        stx RowIds+22       ; any value would do, 0 ends the kernel
        lda #0
        sta RowIds+22
        rts
    ENDM

    BANK 6
LoadRoom6 subroutine
    LOADER 6
    include "../gen/rooms6.inc"
    STUB 6
    BANK 7
LoadRoom7 subroutine
    LOADER 7
    include "../gen/rooms7.inc"
    STUB 7
