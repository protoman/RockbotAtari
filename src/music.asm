; ==============================================================================
; Bank 2 - music (title theme and weapon fanfare), one call per frame
; Sections of 64 steps (sixteenth notes), 6 frames each = 150 BPM. A step byte
; is 0 = hold, 1 = silence, n = sound n-2 of the note tables. The tune is in
; tools/music.py.
; ==============================================================================

; the room image is unused on the screens that play music
musTick     = RowIds        ; frames left in this row
musRow      = RowIds+1
musSec      = RowIds+2
musVol      = RowIds+3      ; per voice
musMask     = RowIds+5      ; per voice: decay speed

MusicTick subroutine
    dec musTick
    bne .envelope
    lda #MUS_FRAMES
    sta musTick
    lda musSec
    bmi .envelope           ; the fanfare is over
    ldx #1
.voice
    ldy musSec
    cpx #0
    bne .second
    lda Mus0Lo,y
    sta tmp
    lda Mus0Hi,y
    jmp .fetch
.second
    lda Mus1Lo,y
    sta tmp
    lda Mus1Hi,y
.fetch
    sta tmp2
    ldy musRow
    lda (tmp),y
    beq .next
    cmp #1
    bne .note
    lda #0
    sta musVol,x
    beq .next
.note
    tay
    lda NoteC-2,y
    sta AUDC0,x
    lda NoteF-2,y
    sta AUDF0,x
    lda NoteE-2,y
    and #$0F
    sta musMask,x
    lda NoteE-2,y
    lsr
    lsr
    lsr
    lsr
    sta musVol,x
.next
    dex
    bpl .voice
    inc musRow
    lda musRow
    cmp #64
    bcc .envelope
    lda #0
    sta musRow
    inc musSec
    lda musSec
    cmp #MUS_FANFARE        ; end of the title theme: loop
    bne .played
    lda #0
    sta musSec
    beq .envelope
.played
    cmp #MUS_SECTIONS       ; end of the end tune: loop
    bne .fan
    lda #MUS_ENDING
    sta musSec
    bne .envelope
.fan
    cmp #MUS_ENDING         ; end of the fanfare: stop
    bne .envelope
    lda #$FF
    sta musSec

.envelope
    ldx #1
.env
    lda frame
    and musMask,x
    bne .out
    ldy musVol,x
    beq .out
    lda musMask,x           ; drums die away, tones settle at 2
    beq .step
    cpy #3
    bcc .out
.step
    dec musVol,x
.out
    lda musVol,x
    sta AUDV0,x
    dex
    bpl .env
    rts

    include "../gen/music.inc"
