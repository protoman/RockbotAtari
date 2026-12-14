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
    FAR 4, SaveLoad         ; beaten = the saved stages (none without a SaveKey)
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
    ldx #ST_PLAY            ; in game the picture is 4 lines shorter, which
    lda #T_VBLANK                 ; leaves more time for the logic
    cpx state
    bne .setV
    lda #T_VPLAY
.setV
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
    beq .music
    cmp #ST_WALK
    beq .music
    cmp #ST_END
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
    FAR 3, UpdateEnemies
    FAR 1, SetupDisplay
.waitV
    lda INTIM
    bne .waitV
    sta WSYNC
    lda savePend            ; bit 0: a save is waiting, bit 7: the demo is running
    and #1
    bne .saveFrame
    lda state               ; the kernels turn the picture on themselves
    cmp #ST_PLAY
    bne .screen
    FAR 1, GameKernel
    jmp .overscan
.screen
    lda state
    cmp #ST_WALK
    bne .notWalk
    FAR 4, WalkKernel
    jmp .overscan
.notWalk
    cmp #ST_SELECT
    bcc .text
    bne .pass
    FAR 5, SelectKernel
    jmp .overscan
.pass
    FAR 6, PassKernel
    jmp .overscan
.text
    FAR 2, ScreenKernel
    jmp .overscan

    ; the SaveKey write takes ~50 lines: spend one black frame on it
.saveFrame
    lda #227
    sta TIM64T
    dec savePend
    FAR 4, SaveStore
.waitS
    lda INTIM
    bne .waitS
    sta WSYNC
    sta WSYNC
    sta WSYNC
    IFNCONST PAL50          ; the PAL timers leave this frame one line longer
    sta WSYNC
    ENDIF

.overscan
    lda #2
    sta VBLANK
    ldx #ST_PLAY
    lda #T_OVER             ; expires mid-line, never on a line boundary
    cpx state
    bne .setO
    lda #T_OPLAY
.setO
    sta TIM64T
    jsr Overscan
    lda state
    cmp #ST_PLAY
    bne .waitO
    lsr loaded              ; a room load already used this frame's time
    bcs .bass
    FAR 3, ActorsOver       ; shots and hits; VBLANK is the busier half
.bass
    lda INTIM               ; the music comes last, and only if there is
    cmp #3                  ; time for it: it must never make a frame late
    bcc .waitO
    jsr GameMusic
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
    bit savePend            ; the demo plays its own input; any real one ends it
    bpl .real
    lda tmp
    beq .demo
    pha
    jsr EnterTitle          ; (it uses tmp)
    pla
    sta buttons             ; held, so it does not count as a press on the title
    lda #0
    sta pressed
    rts
.demo
    lda frame               ; one input byte per 8 frames, per room
    lsr
    lsr
    lsr
    sta tmp2
    lda room
    asl
    asl
    asl
    asl
    asl
    ora tmp2
    tax
    lda DemoScript,x
    sta tmp
.real
    lda buttons
    eor #$FF
    and tmp
    sta pressed
    lda tmp
    sta buttons
    rts

; ------------------------------------------------------------------ states
    ds 2,$EA                ; keeps the dispatch's branches inside one page (the tests count lines)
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
    bne .walk
    jmp WeaponGet
.walk
    cmp #ST_WALK
    bne .ending
    FAR 4, WalkUpdate
    lda state
    cmp #ST_END
    bne .keep
    lda #MUS_ENDING         ; the walk is over: the end tune
    jmp StartMusic
.keep
    rts
.ending
    cmp #ST_SELECT          ; (last, so the other screens keep their exact timing)
    bcc .theEnd
    bne .pass
    jmp SelectUpdate
.pass
    FAR 6, PassUpdate       ; X = what happened
    txa
    bmi .passLeave
    beq .passQuiet
    sec
    sbc #1
    jsr PlaySfx             ; (the sound + 1)
.passQuiet
    jmp Sound
.passLeave
    lsr
    bcc .passBack
    lda #1                  ; a password was taken: keep it on the SaveKey too
    sta savePend
    jmp EnterSelect
.passBack
    lda RowIds+15
    beq .passTitle
    jmp EnterSelect
.passTitle
    jmp EnterTitle
.theEnd
    lda timer
    beq .endWait
    dec timer
    rts
.endWait
    lda pressed
    and #BTN_FIRE
    beq .done
    lda #0                  ; a new game: every stage is open again
    sta beaten
    sta beaten+1
    lda #1
    sta savePend
    jmp EnterTitle
.done
    rts

Title subroutine
    lda buttons             ; idle for 8 seconds: show the demo
    beq .idle
    lda #0
    sta RowIds+7
    beq .active
.idle
    lda frame
    and #1
    bne .active
    inc RowIds+7
    lda RowIds+7
    cmp #240
    bcc .active
    lda #INTRO
    sta level
    lda #0
    sta weapon
    lda #3
    sta lives
    lda savePend
    ora #$80
    sta savePend
    jmp StartLevel
.active
    lda pressed
    and #BTN_FIRE|BTN_JUMP
    beq .noFire
    jmp EnterSelect
.noFire
    lda pressed
    and #BTN_SWAP           ; SELECT: the password
    beq .done
    jmp EnterPass
.done
    rts

; ------------------------------------------------------------------ stage select
; level = the cursor on the 3x3 grid (0..8, row by row), room = the castle stage
; the middle tile would start. A beaten stage is not offered again; the middle
; tile opens when all eight bosses are beaten.
GridLevel:  .byte 1, 2, 3, 4, FIRST_CASTLE, 5, 6, 7, 0
GridRight:  .byte 1, 2, 0, 4, 5, 3, 7, 8, 6
GridLeft:   .byte 2, 0, 1, 5, 3, 4, 8, 6, 7
GridDown:   .byte 3, 4, 5, 6, 7, 8, 0, 1, 2
GridUp:     .byte 6, 7, 8, 0, 1, 2, 3, 4, 5

EnterPass subroutine
    lda state
    sta RowIds+15           ; where to go back to
    lda #0
    sta AUDV0               ; (the fanfare is over)
    sta AUDV1
    sta sfxT
    lda #ST_PASS
    sta state
    FAR 6, PassInit
    rts

; a new game plays the first stage (Chaos City) straight away. After that: the
; cursor goes to the first stage still to play, the castle once all eight are beaten
EnterSelect subroutine
    lda beaten+1            ; the intro stage's bit
    lsr
    bcs .grid
    lda #INTRO
    sta level
    lda #0
    sta weapon
    lda #3
    sta lives
    jmp StartLevel
.grid
    lda #ST_SELECT
    sta state
    lda #0
    sta AUDV0
    sta AUDV1
    sta sfxT
    sta weapon
    ldx #0
.find
    lda GridLevel,x
    jsr StageOpen
    bne .found
    inx
    cpx #9
    bne .find
    ldx #0
.found
    stx level
    rts

; A = a level: Z = 0 when it can be played from the grid
StageOpen subroutine
    cmp #FIRST_CASTLE
    bcs .castle
    tay
    lda BitMask,y
    and beaten
    eor BitMask,y           ; set when not beaten
    rts
.castle
    lda beaten
    cmp #$FF
    bne .no
    lda beaten+1            ; the intro stage too; then open until the whole castle is beaten
    lsr
    bcc .no
    and #$1F
    eor #$1F
    rts
.no
    lda #0
    rts

SelectUpdate subroutine
    lda pressed
    and #BTN_SWAP           ; SELECT: the password
    beq .banner
    jmp EnterPass
.banner
    lda timer               ; the game over banner
    beq .castle
    dec timer
.castle
    ldx #FIRST_CASTLE       ; castle stage = the first one not beaten yet
    lda beaten+1
    lsr                     ; (the intro stage's bit comes first)
.stage
    lsr
    bcc .known
    inx
    cpx #LEVEL_COUNT
    bne .stage
    dex
.known
    stx room
    ldx level
    lda pressed
    and #BTN_RIGHT
    beq .noRight
    lda GridRight,x
    jmp .moved
.noRight
    lda pressed
    and #BTN_LEFT
    beq .noLeft
    lda GridLeft,x
    jmp .moved
.noLeft
    lda pressed
    and #BTN_DOWN
    beq .noDown
    lda GridDown,x
    jmp .moved
.noDown
    lda pressed
    and #BTN_UP
    beq .noMove
    lda GridUp,x
.moved
    sta level
    lda #SFX_SWAP
    jsr PlaySfx
    jmp Sound
.noMove
    jsr Sound
    lda pressed
    and #BTN_FIRE|BTN_JUMP
    beq .done
    ldx level
    lda GridLevel,x
    pha
    jsr StageOpen
    beq .refuse
    pla
    cmp #FIRST_CASTLE
    bcc .go
    lda room
.go
    sta level
    lda #3
    sta lives
    lda #0
    sta weapon
    jmp StartLevel
.refuse
    pla
    lda #SFX_HIT
    jmp PlaySfx
.done
    rts

DEMO_ROOMS = 3                  ; the demo plays the first three rooms of stage 1
    include "demo.inc"

EnterTitle subroutine
    lda #ST_TITLE
    sta state
    sta AUDV0
    sta sfxT
    sta genpad              ; detect the pad again
    asl savePend            ; the demo is over
    lsr savePend
    sta AUDV1
    jmp StartMusic          ; A = 0: the title theme

; A = first section. The player's state lives in RowIds (see bank4.asm).
StartMusic subroutine
    sta RowIds+2            ; section
    lda #0
    sta RowIds+1            ; row
    sta RowIds+3            ; volumes
    sta RowIds+4
    sta RowIds+5
    sta RowIds+6
    sta RowIds+7            ; title: the idle clock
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
    lda #ST_WALK
    sta state
    lda #0
    jsr StartMusic          ; the title theme again, for the walk
    FAR 4, WalkInit
.done
    rts
.next
    jmp EnterPass           ; the password of the new progress, then the grid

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
    bit savePend            ; demo: every room starts at frame 0 so it replays alike
    bpl .notDemo
    lda #0
    sta frame
.notDemo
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
    lda #0                  ; copy the whole room
    sta tx
    jsr RoomBank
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
    FAR 3, InitEnemies
    rts

; the room data and its loader live together in bank 7. X = level,
; tx = what to do (see LOADER in main.asm)
RoomBank subroutine
    lda LevelFirstRoom,x
    clc
    adc room
    sta idx                 ; room number inside the bank
    lda frame               ; blocks: one phase per 128 frames
    asl
    lda #0
    rol
    sta ty
    FAR 7, LoadRoom7
    rts

; ------------------------------------------------------------------ play
Play subroutine
    bit savePend
    bpl .noDemo
    lda pdead               ; the demo ends when he dies or reaches the boss
    bne .demoEnd
    lda room
    cmp #DEMO_ROOMS
    bcc .noDemo
.demoEnd
    jmp EnterTitle
.noDemo
    lda pdead
    beq .alive
    dec pdead
    bne .done
    dec lives
    bne .again
    lda beaten+1
    lsr
    bcs .over
    lda #3                  ; the first stage is played until it is beaten
    sta lives
    jmp StartLevel
.over
    lda #120                ; out of lives: back to the grid
    sta timer
    jsr EnterPass           ; the password first, then the grid with its banner
    lda #120
    sta timer
    rts
.again
    jmp StartRoom
.alive
    lda frame               ; every 128 frames the blocks change
    and #$7F
    bne .noBlocks
    lda #1
    sta tx
    sta loaded              ; no shot and hit work this frame: time is short
    ldx level
    jsr RoomBank
.noBlocks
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
    and beaten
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
    FAR 3, Shoot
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
    lda pinv
    cmp #KNOCK
    bcc .steer
    lda #BTN_LEFT           ; just hit: pushed away from the way we face
    ldx pdir
    beq .push
    lda #BTN_RIGHT
.push
    cmp #0                  ; N flag as below: set for right
    bne .move
.steer
    lda buttons
    and #BTN_LEFT|BTN_RIGHT
    bne .move
    sta pwalk
    jmp .ladder
.move
    bmi .right
    lda #8
    ldx pinv
    cpx #KNOCK
    bcs .keepL          ; knocked back: keep facing
    sta pdir
.keepL
    lda px
    sec
    sbc #1
    sta tmp
    clc
    adc #1                  ; leading edge = new x + 1
    jmp .probe
.right
    lda #0
    ldx pinv
    cpx #KNOCK
    bcs .keepR          ; knocked back: keep facing
    sta pdir
.keepR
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
    lda level               ; mark this stage as beaten (that is also its weapon)
    and #7
    tay
    lda level
    lsr
    lsr
    lsr
    tax
    lda BitMask,y
    and beaten,x
    bne .noSave
    lda BitMask,y
    ora beaten,x
    sta beaten,x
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

    include "sound.asm"
