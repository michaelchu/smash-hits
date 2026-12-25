package main

import (
	"encoding/binary"

	"github.com/gorilla/websocket"
)

// 120 Hz samples use the same 20-byte layout as Lockstep in Godot, with
// byte 2 reserved for the round so a rematch can reject stale input.
func (c *court) input(p *visitor, msg message) bool {
	b := msg.data
	if c.Round == 0 || len(b) != commandSize || binary.LittleEndian.Uint16(b) != commandMagic || b[3] != inputKind {
		return false
	}
	if b[2] != byte(c.Round) {
		return c.Round > 1 && b[2] == byte(c.Round-1)
	}
	if len(p.pending) >= 64 || binary.LittleEndian.Uint32(b[4:]) != c.Frame+uint32(len(p.pending)) || b[14] > maxDoublesAction || b[15]&3 == 3 || b[15]>>2 > maxGesture {
		return false
	}
	x := int64(int16(binary.LittleEndian.Uint16(b[8:])))
	y := int64(int16(binary.LittleEndian.Uint16(b[10:])))
	if x == -32768 || y == -32768 || x*x+y*y > 32768*32768 || binary.LittleEndian.Uint16(b[12:]) == 0x8000 {
		return false
	}
	p.pending = append(p.pending, msg)
	c.flush()
	return true
}

// Every peer receives the exact same ordered frame, including its own
// quantized input. During AI takeover even the gap is recorded in history.
func (c *court) flush() {
	for c.Humans != 0 {
		for _, p := range c.players {
			if p != nil && len(p.pending) == 0 {
				return
			}
		}
		b := make([]byte, bundleSize)
		binary.LittleEndian.PutUint32(b, c.Frame)
		b[4] = byte(c.Humans &^ c.skip)
		c.skip = 0
		var tag uint32
		for id, p := range c.players {
			if p == nil {
				continue
			}
			input := p.pending[0].data
			p.pending = p.pending[1:]
			stamp := binary.LittleEndian.Uint32(input[16:])
			if stamp != 0 {
				if tag != 0 && tag != stamp {
					c.close("Doubles match out of sync")
					return
				}
				tag = stamp
			}
			copy(b[5+id*commandSize:], input)
		}
		frame := message{websocket.BinaryMessage, b}
		c.history[c.Frame%historySize] = frame
		c.Frame++
		for _, p := range c.players {
			if p != nil {
				p.queue(frame)
			}
		}
	}
}
