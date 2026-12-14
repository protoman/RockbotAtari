; ==============================================================================
; ROCKBOT 2600 - 32K, F4 bankswitching, NTSC
;   bank 0  main loop and game logic (the home bank)
;   bank 1  gameplay kernel and display setup, row tables, sprites
;   bank 2  title / weapon-get / ending screens, music
;   bank 3  enemies, bosses, shots and collisions
;   bank 4  SaveKey and the ending walk
;   bank 5    the stage select screen
;   bank 6    the password screen
;   bank 7  every room and their loader
; ==============================================================================
    processor 6502
    include "vcs.inc"
    include "colors.inc"
    include "ram.inc"

; ---- states
ST_TITLE    = 0
ST_PLAY     = 1
ST_GET      = 2
ST_END      = 3
ST_WALK     = 4         ; the walk before the end screen
ST_SELECT   = 5         ; the grid of stages
ST_PASS     = 6         ; the password screen
INTRO       = 8         ; level of the first stage, Chaos City: no weapon, not in the grid

EN_HELMET   = 1
EN_WALKER   = 2
EN_BEE      = 3
EN_JUMPER   = 4
EN_TURRET   = 5
EN_BOSS     = 6
EN_PICKUP   = 7         ; energy capsule left by a dead enemy (HP 0)
EN_BOOM     = 8         ; the explosion of a dead enemy (HP 0)
EN_BLADE    = 11        ; rolls along the floor, twice as fast as a walker
EN_BAT      = 12        ; hangs until you pass under it, then swoops
EN_CHARGER  = 13        ; charges along the floor when you are level with it
BOOM_TIME   = 16
BLAST       = $F0       ; shotT of a detonating dynamite
BLAST_END   = $F8
HEAL        = 2         ; HP per capsule
KNOCK       = 50        ; pushed back while pinv is at least this (it starts at 60)
HELMET_OPEN = 64        ; frames closed out of 128

    MAC SFXLENGTHS      ; frames per sound effect, in SFX_ order
        .byte 8,  10, 10, 5,  18, 30, 8,  3
    ENDM

; ---- TIM64T values for the blank areas, chosen to expire in mid line
    IFCONST PAL50
T_VBLANK    = 72            ; 25 more lines than NTSC above the picture
T_VPLAY     = 72
T_OVER      = 65            ; and 25 below
T_OPLAY     = 69
MUS_FRAMES  = 5             ; same tempo at 50 frames a second
    ELSE
T_VBLANK    = 43
T_VPLAY     = 44
T_OVER      = 35
T_OPLAY     = 39
MUS_FRAMES  = 6
    ENDIF

; ---- weapons
W_BOMB      = 1
W_QUAKE     = 2
W_PETALS    = 3
W_SONAR     = 4
W_STORM     = 5
W_STAR      = 6
W_DYNAMITE  = 7
W_CHAIN     = 8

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
COL_ENERGY  = C_1A       ; player energy bar: yellow
COL_BOSS    = C_0E       ; boss bar: white
COL_LOST    = C_42       ; lost part of both: red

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
; tx = 0: copy the room, 1: only set the disappearing blocks. ty = their phase.
    MAC LOADER
        ldx idx             ; room index inside this bank
        lda RoomLo{1},x
        sta tmp
        lda RoomHi{1},x
        sta tmp2
        lda tx
        beq .copy
        jmp .blocks
.copy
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
.blocks
        ldy #39             ; two entries: half row, id in phase 0, in phase 1
.block
        lda (tmp),y
        bmi .none
        tax
        sty tx
        lda ty
        beq .phase0
        iny
.phase0
        iny
        lda (tmp),y
        sta RowIds,x
        ldy tx
.none
        iny
        iny
        iny
        cpy #45
        bne .block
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
    include "music.asm"
    STUB 2
    BANK 3
    include "actors.asm"
    STUB 3
    BANK 4
    include "savekey.asm"
    include "walk.asm"
    STUB 4
    BANK 5
    include "select.asm"
    STUB 5
    BANK 6
    include "pass.asm"
    STUB 6
    BANK 7
LoadRoom7 subroutine
    LOADER 7
    include "../gen/rooms7.inc"
    STUB 7
