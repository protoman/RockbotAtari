; ==============================================================================
; Bank 0 - main loop and game logic (home bank)
; ==============================================================================
    include "../gen/levels.inc"

ColdStart subroutine
    sei
    cld
    ldx #0
    txa
.clear
    dex
    txs
    pha
    bne .clear              ; clears TIA and RAM, leaves SP = $FF
    FAR 2, SaveLoad         ; cleared = stages beaten (0 without a SaveKey)
    jsr EnterTitle

; ------------------------------------------------------------------ frame loop
MainLoop subroutine
    lda #2
    sta VBLANK
    sta VSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC
    lda #0
    sta VSYNC
    lda #43
    sta TIM64T
    inc frame
    jsr ReadInput
    lda pressed
    and #BTN_RESET
    beq .noReset
    jsr EnterTitle
.noReset
    lda state
    beq .music
    cmp #ST_GET
    bne .sfx
.music
    FAR 2, MusicTick        ; title theme or weapon fanfare
    jmp .sounded
.sfx
    jsr Sound
.sounded
    lda state
    cmp #ST_PLAY
    bne .waitV
    jsr UpdateEnemies
    FAR 1, SetupDisplay
.waitV
    lda INTIM
    bne .waitV
    sta WSYNC
    lda savePend
    bne .saveFrame
    lda state               ; the kernels turn the picture on themselves
    cmp #ST_PLAY
    bne .screen
    FAR 1, GameKernel
    jmp .overscan
.screen
    FAR 2, ScreenKernel
    jmp .overscan

    ; the SaveKey write takes ~50 lines: spend one black frame on it
.saveFrame
    lda #227
    sta TIM64T
    lda #0
    sta savePend
    FAR 2, SaveStore
.waitS
    lda INTIM
    bne .waitS
    sta WSYNC
    sta WSYNC
    sta WSYNC
    sta WSYNC

.overscan
    lda #2
    sta VBLANK
    lda #35                 ; expires mid-line, never on a line boundary
    sta TIM64T
    jsr Overscan
    lda state
    cmp #ST_PLAY
    bne .waitO
    lsr loaded              ; a room load already used this frame's time
    bcs .waitO
    jsr Collisions          ; here, not in VBLANK: that is the busier half
.waitO
    lda INTIM
    bne .waitO
    sta WSYNC
    jmp MainLoop

; ------------------------------------------------------------------ input
ReadInput subroutine
    lda SWCHA
    eor #$FF
    and #$F0
    sta tmp
    bit INPT4
    bmi .noFire
    ora #BTN_FIRE
    sta tmp
.noFire
    ; Genesis pad: the pad drives pin 9 high and pulls it low for C. A CX40
    ; leaves it floating (reads low), so only count it once seen high.
    bit INPT1
    bpl .low
    lda state
    bne .noC
    inc genpad
    bne .noC
    dec genpad
    bne .noC
.low
    lda genpad
    beq .noC
    lda tmp
    ora #BTN_JUMP
    sta tmp
.noC
    bit INPT5
    bpl .swap
    lda SWCHB
    and #$02
    bne .noSwap
.swap
    lda tmp
    ora #BTN_SWAP
    sta tmp
.noSwap
    lda SWCHB
    and #$01
    bne .noRst
    lda tmp
    ora #BTN_RESET
    sta tmp
.noRst
    lda buttons
    eor #$FF
    and tmp
    sta pressed
    lda tmp
    sta buttons
    rts

; ------------------------------------------------------------------ states
Overscan subroutine
    lda state
    bne .notTitle
    jmp Title
.notTitle
    cmp #ST_PLAY
    bne .msg
    jmp Play
.msg
    cmp #ST_GET
    bne .ending
    jmp WeaponGet
.ending
    ; ending
    lda timer
    beq .endWait
    dec timer
    rts
.endWait
    lda pressed
    and #BTN_FIRE
    beq .done
    jmp EnterTitle
.done
    rts

Title subroutine
    lda pressed
    and #BTN_RIGHT|BTN_UP|BTN_SWAP
    beq .noNext
    inc level
.noNext
    lda pressed
    and #BTN_LEFT|BTN_DOWN
    beq .noPrev
    dec level
.noPrev
    lda level               ; wrap around all stages
    bpl .low
    lda #LEVEL_COUNT-1
.low
    cmp #LEVEL_COUNT
    bcc .wrapped
    lda #0
.wrapped
    sta level
    lda pressed
    and #BTN_FIRE|BTN_JUMP
    beq .done
    ; a stage picked here starts with the weapons of every stage before it
    ldx level
    cpx #FIRST_CASTLE
    bcc .before
    ldx #FIRST_CASTLE       ; the castle: every weapon
.before
    lda WeaponsBefore,x
    sta owned
    lda #0
    sta weapon
    jmp StartLevel
.done
    rts

WeaponsBefore:
    .byte $00,$01,$03,$07,$0F,$1F,$3F,$7F,$FF

EnterTitle subroutine
    lda #ST_TITLE
    sta state
    sta AUDV0
    sta sfxT
    sta genpad              ; detect the pad again
    sta AUDV1
    jsr StartMusic          ; A = 0: the title theme
    lda cleared             ; preselect the first stage not beaten yet
    cmp #LEVEL_COUNT
    bcc .ok
    lda #LEVEL_COUNT-1      ; all beaten: the last stage
.ok
    sta level
    rts

; A = first section. The player's state lives in RowIds (see bank4.asm).
StartMusic subroutine
    sta RowIds+2            ; section
    lda #0
    sta RowIds+1            ; row
    sta RowIds+3            ; volumes
    sta RowIds+4
    sta RowIds+5
    sta RowIds+6
    lda #1
    sta RowIds              ; first row on the next frame
    rts

WeaponGet subroutine
    lda timer
    beq .ready
    dec timer
    rts
.ready
    lda pressed
    and #BTN_FIRE
    beq .done
    lda level
    cmp #LEVEL_COUNT-1
    bcc .next
    lda #0
    sta AUDV1               ; the fanfare may still be playing
    lda #ST_END
    sta state
    lda #90
    sta timer
.done
    rts
.next
    inc level
    jmp StartLevel

StartLevel subroutine
    lda #0
    sta AUDV0               ; stop the music
    sta AUDV1
    sta room
    sta php                 ; 0: StartRoom fills the bar
    lda #ST_PLAY
    sta state
    ; fall through
StartRoom subroutine
    ldx level
    lda php                 ; empty: a new stage, or the player died
    beq .refill
    lda room                ; HP carries over, except into the boss room
    cmp LevelBossRoom,x
    bne .keepHP
.refill
    lda #MAX_HP
    sta php
.keepHP
    lda LevelFirstRoom,x
    clc
    adc room
    sta idx                 ; room number inside its bank
    cpx #FIRST_CASTLE
    bcs .castle
    cpx #FIRST_HIGH_LEVEL
    bcs .high
    FAR 7, LoadRoom7
    jmp .loaded
.high
    FAR 6, LoadRoom6
    jmp .loaded
.castle
    FAR 4, LoadRoom4
.loaded
    lda #0
    sta sx
    sta ex
    sta vy
    sta vyf
    sta pyf
    sta pdead
    sta pinv
    sta pdir
    sta doorOpen
    sta timer
    sta jclk
    sta pwalk
    lda #1
    sta loaded
    lda #P_GROUND
    sta pstate
    ldx #2
.en
    stx idx
    txa
    asl
    adc idx                 ; record offset = 3 * enemy
    tay
    lda enType,y
    and #$0F
    tay
    lda TypeHP,y
    sta enHP,x
    lda #0
    sta enHurt,x
    txa
    asl
    asl
    asl
    asl                     ; stagger the timers
    sta enT,x
    lda #$FF                ; face left
    sta enDir,x
    dex
    bpl .en
    rts

TypeHP:
    .byte 0, 2, 2, 1, 2, 3, BOSS_HP

; ------------------------------------------------------------------ play
Play subroutine
    lda pdead
    beq .alive
    dec pdead
    bne .done
    jmp StartRoom
.alive
    lda pressed
    and #BTN_SWAP
    beq .noSwap
    jsr NextWeapon
.noSwap
    lda pinv
    beq .noInv
    dec pinv
.noInv
    jsr PlayerInput
    jsr PlayerPhysics
    jsr UpdateShots
    jsr RoomExit
.done
    rts

; cycle buster -> owned weapons -> buster
NextWeapon subroutine
    ldx weapon
.next
    inx
    cpx #9
    bcs .zero
    lda BitMask-1,x
    and owned
    beq .next
    stx weapon
    jmp .sfx
.zero
    ldx #0
    stx weapon
.sfx
    lda #SFX_SWAP
    jmp PlaySfx

BitMask:
    .byte $01,$02,$04,$08,$10,$20,$40,$80

; ------------------------------------------------------------------ player
PlayerInput subroutine
    lda pressed
    and #BTN_FIRE
    beq .noFire
    lda buttons
    and #BTN_DOWN           ; down + action: next weapon, no shot
    beq .shoot
    jsr NextWeapon
    jmp .noFire
.shoot
    jsr Shoot
.noFire
    lda pressed
    and #BTN_JUMP           ; Genesis C: jumps from the ground or a ladder
    beq .stick
    lda pstate
    bne .jump
.stick
    lda pressed
    and #BTN_UP             ; stick up jumps, unless there is a ladder to climb
    beq .noJump
    lda pstate
    cmp #P_GROUND
    bne .noJump
    lda py
    clc
    adc #7
    jsr TouchesLadder
    bne .noJump
.jump
    lda #P_AIR
    sta pstate
    lda #$FE
    sta vy
    lda #$80
    sta vyf
    lda #SFX_JUMP
    jsr PlaySfx
.noJump

    ; ---- left / right
    lda buttons
    and #BTN_LEFT|BTN_RIGHT
    bne .move
    sta pwalk
    jmp .ladder
.move
    bmi .right
    lda #8
    sta pdir
    lda px
    sec
    sbc #1
    sta tmp
    clc
    adc #1                  ; leading edge = new x + 1
    jmp .probe
.right
    lda #0
    sta pdir
    lda px
    clc
    adc #1
    sta tmp
    adc #6                  ; leading edge = new x + 6
.probe
    sta tx
    jsr BodyHitsWall
    bne .ladder
    lda tmp
    cmp #8
    bcc .ladder
    cmp #153
    bcs .ladder
    sta px
    inc pwalk
    lda pstate
    cmp #P_LADDER
    bne .ladder
    lda #P_AIR              ; stepped off the ladder
    sta pstate
    lda #0
    sta vy
    sta vyf

    ; ---- ladders
.ladder
    lda pstate
    cmp #P_LADDER
    beq .climb
    lda buttons
    and #BTN_UP
    beq .tryDown
    lda vy
    bmi .done               ; still rising from a jump
    lda py
    clc
    adc #7
    jsr TouchesLadder
    beq .done
    jmp .grab
.tryDown
    lda buttons
    and #BTN_DOWN
    beq .done
    lda pstate
    cmp #P_GROUND
    bne .done
    lda py
    clc
    adc #8
    jsr TouchesLadder
    beq .done
.grab
    lda ladderX
    sta px
    lda #P_LADDER
    sta pstate
    lda #0
    sta vy
    sta vyf
    sta pyf
.done
    rts

.climb
    lda frame
    and #1
    beq .done
    lda buttons
    and #BTN_UP
    beq .down
    lda py
    beq .done
    dec py
    lda py
    clc
    adc #7
    jsr TouchesLadder
    bne .done
    lda #P_GROUND           ; reached the top
    sta pstate
    rts
.down
    lda buttons
    and #BTN_DOWN
    beq .done
    lda px
    clc
    adc #3
    sta tx
    lda py
    clc
    adc #8
    jsr IsWall
    bne .landed
    lda py
    clc
    adc #8
    jsr TouchesLadder
    beq .loose
    inc py
    rts
.loose
    lda #P_AIR
    sta pstate
    rts
.landed
    lda #P_GROUND
    sta pstate
    rts

; A = pair y. Z=0 when the player overlaps a ladder on that line.
TouchesLadder subroutine
    sta ty
    lda px
    sec
    sbc ladderX
    clc
    adc #4
    cmp #9                  ; |px - ladderX| <= 4
    bcs .no
    lda ty
    lsr
    lsr
    cmp #22
    bcs .no
    tay
    ldx RowIds,y
    lda LadderRows,x
    rts
.no
    lda #0
    rts

PlayerPhysics subroutine
    lda pstate
    cmp #P_LADDER
    beq .toHazards
    cmp #P_GROUND
    bne .air
    jsr FeetOnFloor
    beq .fell
.toHazards
    jmp .hazards
.fell
    lda #P_AIR              ; walked off a ledge
    sta pstate
    lda #0
    sta vy
    sta vyf
    sta pyf
.air
    lda vyf
    clc
    adc #$10                ; gravity
    sta vyf
    bcc .noC
    inc vy
.noC
    lda vy
    bmi .vok
    cmp #2
    bcc .vok
    lda #2
    sta vy
    lda #0
    sta vyf
.vok
    lda py
    sta tmp2                ; old y
    lda pyf
    clc
    adc vyf
    sta pyf
    lda py
    adc vy
    sta py
    lda vy
    bpl .fall
    ; ---- rising
    lda py
    bpl .head               ; y < 88, so bit 7 means it went above the screen
    lda #0
    sta py
    beq .bump
.head
    lda px
    clc
    adc #1
    sta tx
    lda py
    jsr IsWall
    bne .ceil
    lda px
    clc
    adc #6
    sta tx
    lda py
    jsr IsWall
    beq .hazards
.ceil
    lda py
    ora #3
    clc
    adc #1
    sta py
.bump
    lda #0
    sta vy
    sta vyf
    beq .hazards
.fall
    lda py
    clc
    adc #8
    and #$FC                ; the half-row boundary at or above the feet
    sta tmp                 ; did the feet cross it this frame?
    lda tmp2
    clc
    adc #8
    cmp tmp
    beq .check
    bcs .hazards
.check
    lda tmp
    sec
    sbc #8
    ldx py                  ; try standing on the boundary
    sta py
    stx tmp2
    jsr FeetOnFloor
    bne .land
    lda tmp2
    sta py
    jmp .hazards
.land
    lda #P_GROUND
    sta pstate
    lda #0
    sta vy
    sta vyf
    sta pyf
    lda sfxT                ; a small pop, unless something else is sounding
    bne .hazards
    lda #SFX_LAND
    jsr PlaySfx
.hazards
    lda py
    cmp #80
    bcs .die                ; fell out of the room
    lda px
    clc
    adc #2
    sta tx
    lda py
    clc
    adc #7
    jsr IsSpike
    bne .die
    lda px
    clc
    adc #5
    sta tx
    lda py
    clc
    adc #7
    jsr IsSpike
    bne .die
    rts
.die
    jmp KillPlayer

KillPlayer subroutine
    lda #0
    sta php
    lda #60
    sta pdead
    lda #SFX_DIE
    jmp PlaySfx

; Z=0 when there is floor right under the player's feet
FeetOnFloor subroutine
    lda py
    and #3
    bne .no
    lda px
    clc
    adc #2
    sta tx
    lda py
    clc
    adc #8
    jsr IsFloor
    bne .yes
    lda px
    clc
    adc #5
    sta tx
    lda py
    clc
    adc #8
    jmp IsFloor
.no
    lda #0
.yes
    rts

; tx = leading x. Z=0 when head, middle or feet would be inside a wall.
BodyHitsWall subroutine
    lda py
    jsr IsWall
    bne .yes
    lda py
    clc
    adc #4
    jsr IsWall
    bne .yes
    lda py
    clc
    adc #7
    jmp IsWall
.yes
    rts

; ------------------------------------------------------------------ the map
; tx = pixel x, A = pair y -> Y = row id, X = column bit mask, A = column byte
Locate subroutine
    lsr
    lsr
    cmp #22
    bcc .in
    lda #22                 ; terminator row: empty
.in
    tay
    lda RowIds,y
    tay
    lda tx
    lsr
    lsr
    lsr
    pha
    and #7
    tax
    lda ColBit,x
    tax
    pla
    lsr
    lsr
    lsr
    rts
ColBit:
    .byte $80,$40,$20,$10,$08,$04,$02,$01

    MAC PROBE           ; PROBE table
        subroutine
        jsr Locate
        cmp #1
        beq .one
        bcs .two
        txa
        and {1}0,y
        rts
.one
        txa
        and {1}1,y
        rts
.two
        txa
        and {1}2,y
        rts
    ENDM

IsWall:
    PROBE Wall
IsFloor:
    PROBE Floor
IsSpike:
    PROBE Spike

    include "../gen/rows_logic.inc"

; ------------------------------------------------------------------ shots
Shoot subroutine
    lda sx
    bne .done
    ldx weapon
    lda pdir
    bne .left
    lda ShotSpeed,x
    sta sdx
    lda px
    clc
    adc #8
    bne .set
.left
    lda #0
    sec
    sbc ShotSpeed,x
    sta sdx
    lda px
    sec
    sbc #2
.set
    sta sx
    lda py
    clc
    adc #3
    sta sy
    lda #SFX_SHOT
    jmp PlaySfx
.done
    rts

; per weapon: pixels per frame
ShotSpeed:  .byte 3,   2,   4,   2,   3,   3,   4,   2,   3
UpdateShots subroutine
    lda sx
    beq .enemy
    clc
    adc sdx
    sta sx
    cmp #8
    bcc .killS
    cmp #152
    bcs .killS
    sta tx
    lda sy
    jsr IsWall
    beq .enemy
.killS
    lda #0
    sta sx
.enemy
    lda ex
    beq .done
    clc
    adc edx
    sta ex
    cmp #8
    bcc .killE
    cmp #152
    bcs .killE
    sta tx
    lda ey
    jsr IsWall
    beq .done
.killE
    lda #0
    sta ex
.done
    rts

; ------------------------------------------------------------------ doors
RoomExit subroutine
    lda doorOpen
    beq .done
    ldx level
    lda room
    cmp LevelBossRoom,x
    bne .door
    ; boss beaten: a short pause, then the new weapon
    dec timer
    bne .done
    cpx #FIRST_CASTLE
    bcs .noWeapon           ; castle bosses give nothing
    lda BitMask,x
    ora owned
    sta owned
.noWeapon
    inx
    cpx cleared
    bcc .noSave
    beq .noSave
    stx cleared
    lda #1
    sta savePend
.noSave
    lda #ST_GET
    sta state
    lda #60
    sta timer
    lda #0
    sta sfxT
    lda #MUS_FANFARE
    jmp StartMusic
.door
    lda px
    cmp #147
    bcc .done
    inc room
    jmp StartRoom
.done
    rts

    include "enemies.asm"
    include "sound.asm"
