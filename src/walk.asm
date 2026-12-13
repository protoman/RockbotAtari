; ==============================================================================
; Bank 3 - the ending: the robot walks home along a pier, from right to left,
; while three layers scroll at their own speeds and the day turns to night.
;
; 24 bands of 8 lines. A band has one background colour, one playfield colour
; and one of twelve 20-pixel playfield rows, which the program rotates a pixel
; at a time to scroll them. The first line of a band writes everything from
; values worked out during the band before, so the changes land in the
; horizontal blank; the hero is player 0, four rows of two lines per band.
; The game's own RAM is free during the ending: the rows live in the room
; image and the enemy table, the rest in the kernel pointers.
; ==============================================================================

wHp         = p0g       ; hero gfx of this band
wBK         = p0m
wPC         = p0m+1
w0          = p1g       ; PF0, PF1, PF2 of the band
w1          = p1g+1
w2          = p1m
wBnd        = p1m+1     ; band being drawn
wOff        = m0m       ; 24 * phase of the day
wFr         = m0m+1     ; low byte of this step's hero frame
wT          = m1m       ; steps walked
wX          = m1m+1     ; hero x
; frames left until each layer, and the hero, move on (free during the ending)
cStep       = jclk
cSky        = sy
cWave       = sdx
cLamp       = ey
cDeck       = edx

; offsets from RowIds of the twelve rows (zero row last)
R_SKY       = 8         ; stars, stars, three clouds: contiguous
R_WAVE      = 23
R_LAMP      = enRec-RowIds
R_RAIL      = R_LAMP+9
R_ZERO      = R_LAMP+18
WALK_END    = 127       ; steps in the walk, a pixel each
STEP_FRAMES = 24        ; frames per step: the walk takes about 51 seconds
SKY_FRAMES  = 91        ; the layers' speeds, the nearer the faster
WAVE_FRAMES = 23
LAMP_FRAMES = 11
DECK_FRAMES = 6

WalkInit subroutine
    ldx #17
.sky
    lda WalkRows,x
    sta RowIds+8,x
    dex
    bpl .sky
    ldx #17
.low
    lda WalkRows+18,x
    sta enRec,x
    dex
    bpl .low
    lda #1
    sta cStep
    sta cSky
    sta cWave
    sta cLamp
    sta cDeck
    lda #0
    sta enRec+18
    sta enRec+19
    sta enRec+20
    sta wT
    lda #136
    sta wX
    lda #>WalkGfx
    sta wHp+1
    rts

; once a frame, in the overscan
WalkUpdate subroutine
    dec cStep
    bne .still
    lda #STEP_FRAMES
    sta cStep
    dec wX
    inc wT
.still
    lda frame               ; legs: run, stand, run, stand, every 8 frames
    lsr
    lsr
    lsr
    and #3
    asl
    asl
    asl
    clc
    adc #<WalkGfx
    sta wFr
    lda wT                  ; phase of the day, 16 steps each
    lsr
    lsr
    lsr
    lsr
    asl
    asl
    asl
    sta tmp                 ; 8 * phase
    asl
    clc
    adc tmp
    sta wOff                ; 24 * phase
    dec cSky
    bne .noSky
    lda #SKY_FRAMES
    sta cSky
    ldx #R_SKY
    ldy #5
    jsr WalkRot
.noSky
    dec cWave
    bne .noWave
    lda #WAVE_FRAMES
    sta cWave
    ldx #R_WAVE
    ldy #1
    jsr WalkRot
.noWave
    dec cLamp
    bne .noLamp
    lda #LAMP_FRAMES
    sta cLamp
    ldx #R_LAMP
    ldy #3
    jsr WalkRot
.noLamp
    dec cDeck
    bne .noDeck
    lda #DECK_FRAMES
    sta cDeck
    ldx #R_RAIL
    ldy #3
    jsr WalkRot
.noDeck
    lda wT
    cmp #WALK_END
    bcs .over
    lda pressed             ; fire skips it
    and #BTN_FIRE
    beq .out
.over
    lda #0
    sta AUDV0
    sta AUDV1
    lda #ST_END
    sta state
    lda #90
    sta timer
.out
    rts

; X = first row (offset from RowIds), Y = number of rows
WalkRot subroutine
.row
    jsr WalkRotRow
    inx
    inx
    inx
    dey
    bne .row
    rts

; one row a pixel to the right: 20 pixels in PF0 (bits 4-7, left to right),
; PF1 (bits 7-0) and PF2 (bits 0-7); the pixel that leaves comes back
WalkRotRow subroutine
    lda RowIds,x
    lsr
    lsr
    lsr
    lsr
    sta tmp
    lda RowIds+2,x
    cmp #$80                ; carry = the last pixel
    lda tmp
    rol
    asl
    asl
    asl
    asl                     ; carry = the pixel leaving PF0
    sta RowIds,x
    ror RowIds+1,x
    rol RowIds+2,x
    rts

    MAC WNEXT               ; the colours and playfield of the next band
    inc wBnd
    lda wBnd
    clc
    adc wOff
    tax
    lda WalkBK,x
    sta wBK
    lda WalkPC,x
    sta wPC
    ldy wBnd
    ldx WalkBandRow,y
    lda RowIds,x
    sta w0
    lda RowIds+1,x
    sta w1
    lda RowIds+2,x
    sta w2
    ENDM

WalkKernel subroutine
    lda #0
    sta COLUBK
    sta PF0
    sta PF1
    sta PF2
    sta GRP0
    sta GRP1
    sta ENAM0
    sta ENAM1
    sta ENABL
    sta CTRLPF
    sta wBnd
    lda #5                  ; double width, facing left
    sta NUSIZ0
    lda #8
    sta REFP0
    ldx weapon
    lda WalkHeroCol,x
    sta COLUP0
    lda wX
    sec
    sbc #3                  ; WalkPos lands on pixel A+3
    ldx #0
    jsr WalkPos             ; band 0 is black: it holds the setting up
    sta WSYNC
    sta HMOVE
    WNEXT
    sta WSYNC
    jsr WalkHero
    ldx #4
.black
    sta WSYNC
    dex
    bne .black
    lda #0
    sta VBLANK              ; the picture starts
.band
    sta WSYNC               ; line 1: every change, in the horizontal blank
    lda wBK
    sta COLUBK
    lda wPC
    sta COLUPF
    lda w0
    sta PF0
    lda w1
    sta PF1
    lda w2
    sta PF2
    ldy #0
    lda (wHp),y
    sta GRP0
    sta WSYNC               ; line 2
    WNEXT
    sta WSYNC               ; line 3
    ldy #1
    lda (wHp),y
    sta GRP0
    sta WSYNC
    sta WSYNC               ; line 5
    ldy #2
    lda (wHp),y
    sta GRP0
    sta WSYNC
    sta WSYNC               ; line 7
    ldy #3
    lda (wHp),y
    sta GRP0
    sta WSYNC               ; line 8
    jsr WalkHero
    lda wBnd
    cmp #24
    beq .done
    jmp .band
.done
    sta WSYNC
    rts

; the hero's graphics for the band that is about to start
WalkHero subroutine
    ldy wBnd
    lda WalkHeroOff,y
    beq .none
    clc
    adc wFr
    sta wHp
    rts
.none
    lda #<WalkGfx
    sta wHp
    rts

; coarse and fine position of player X, as on the text screens
WalkPos subroutine
    sta WSYNC
    sec
.div
    sbc #15
    bcs .div
    eor #7
    asl
    asl
    asl
    asl
    sta HMP0,x
    sta RESP0,x
    rts

WalkBandRow:                ; the playfield row of each band
    .byte R_ZERO, R_SKY, R_ZERO, R_SKY+3, R_ZERO, R_SKY+6, R_SKY+9, R_SKY+12
    .byte R_ZERO, R_ZERO, R_ZERO, R_ZERO, R_WAVE, R_ZERO
    .byte R_LAMP, R_LAMP+3, R_LAMP+3, R_LAMP+6
    .byte R_RAIL, R_RAIL+3, R_RAIL+6, R_RAIL+3, R_RAIL+6, R_WAVE
WalkHeroOff:                ; the robot stands in bands 16 and 17
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,4,8,0,0,0,0,0,0
WalkHeroCol:
    .byte C_66, C_46, C_F6, C_5C, C_9C, C_1C, C_8A, C_38, C_C8

    include "../gen/walk.inc"
