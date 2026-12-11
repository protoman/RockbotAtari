; ==============================================================================
; ROCKBOT 2600 - 32K, F4 bankswitching, NTSC
;   bank 0  main loop and game logic (the home bank)
;   bank 1  gameplay kernel and display setup, row tables, sprites
;   bank 2  title / weapon-get / ending screens, music, SaveKey
;   bank 3  enemies, bosses, shots and collisions
;   bank 4  rooms, castle stages 9-13, and their loader
;   bank 5  free
;   bank 6  rooms, stages 5-8, and their loader
;   bank 7  rooms, stages 1-4, and their loader
; ==============================================================================
    processor 6502
    include "vcs.inc"
    include "ram.inc"

; ---- states
ST_TITLE    = 0
ST_PLAY     = 1
ST_GET      = 2
ST_END      = 3

EN_HELMET   = 1
EN_WALKER   = 2
EN_BEE      = 3
EN_JUMPER   = 4
EN_TURRET   = 5
EN_BOSS     = 6
EN_PICKUP   = 7         ; energy capsule left by a dead enemy (HP 0)
EN_BOOM     = 8         ; the explosion of a dead enemy (HP 0)
BOOM_TIME   = 16
HEAL        = 2         ; HP per capsule
KNOCK       = 50        ; pushed back while pinv is at least this (it starts at 60)
HELMET_OPEN = 64        ; frames closed out of 128

    MAC SFXLENGTHS      ; frames per sound effect, in SFX_ order
        .byte 8,  10, 10, 5,  18, 30, 8,  3
    ENDM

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

; ---- every bank carries this block at $FFE0. The 2600 may power up in any bank,
; so each one has the reset vectors and a stub that switches to the home bank.
RESET       = $FFE0
FARCALL     = $FFE6     ; X = bank, farVec = routine (ends with RTS)
FARJMP      = $FFF0
HOME        = 0
HOMESPOT    = $FFF4+HOME

    MAC BANK
        org {1} * $1000
        rorg $F000
    ENDM

    MAC STUB
        org {1} * $1000 + $FE0
        rorg $FFE0
        lda HOMESPOT
        jmp ColdStart
        lda $FFF4,x
        jsr FARJMP
        lda HOMESPOT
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

; ---- rooms. Every room bank holds the same loader with their own tables.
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
        iny
        lda (tmp),y
        sta doorRow
        stx RowIds+22       ; any value would do, 0 ends the kernel
        lda #0
        sta RowIds+22
        rts
    ENDM

    seg code
    BANK 0
    include "logic.asm"
    STUB 0
    BANK 1
    include "kernel.asm"
    STUB 1
    BANK 2
    include "screens.asm"
    include "savekey.asm"
    include "music.asm"
    STUB 2
    BANK 3
    include "actors.asm"
    STUB 3
    BANK 4
LoadRoom4 subroutine
    LOADER 4
    include "../gen/rooms4.inc"
    STUB 4
    BANK 5
    STUB 5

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
