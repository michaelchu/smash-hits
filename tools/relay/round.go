package main

import (
	"crypto/rand"
	"encoding/binary"
	"math/bits"
	"time"
)

func (c *court) start() {
	if c.Round == 0 {
		c.history = make([]message, historySize)
	}
	c.Round++
	c.Frame = 0
	c.Votes = 0
	c.skip = 0
	c.Swaps = [4]int{-1, -1, -1, -1}
	c.CPU = 15 ^ c.Humans
	c.Lead = initialLead
	var seed [4]byte
	rand.Read(seed[:])
	c.Seed = binary.LittleEndian.Uint32(seed[:]) & 0x7fffffff
	for i, p := range c.players {
		if p == nil {
			c.tickets[i] = ticket{}
			continue
		}
		p.pending = nil
		c.Lead = max(c.Lead, min(32, ((p.rtt+25)*tickRate+999)/1000))
	}
	c.expire(matchTime)
	c.watchdog()
	c.announce()
}

// A sleeping browser can keep answering WebSocket pings without sending
// commands. Disconnect only the missing seats so their partners can play.
func (c *court) watchdog() {
	round, frame := c.Round, c.Frame
	time.AfterFunc(5*time.Second, func() {
		c.hub.mu.Lock()
		defer c.hub.mu.Unlock()
		if c.hub.rooms[c.Code] != c || c.Round != round {
			return
		}
		if c.checkProgress(round, frame) {
			c.watchdog()
		}
	})
}

// A departure may start a new round with its own watchdog or flush a stalled frame.
func (c *court) checkProgress(round int, frame uint32) bool {
	for _, p := range c.players {
		if c.Frame != frame {
			break
		}
		if p != nil && len(p.pending) == 0 {
			c.leave(p, "Input timeout", true)
			if c.Round != round || c.hub.rooms[c.Code] != c {
				return false
			}
		}
	}
	return true
}

func (c *court) expire(after time.Duration) {
	if c.timer != nil {
		c.timer.Stop()
	}
	round := c.Round
	c.timer = time.AfterFunc(after, func() {
		c.hub.mu.Lock()
		defer c.hub.mu.Unlock()
		if c.hub.rooms[c.Code] == c && c.Round == round {
			c.close("Room expired")
		}
	})
}

func (c *court) close(reason string) {
	delete(c.hub.rooms, c.Code)
	c.hub.admission.invites.Delete(c.Code)
	c.timer.Stop()
	for i, p := range c.players {
		if p != nil {
			p.court = nil
			c.players[i] = nil
			p.stop <- reason
		}
	}
}

func (c *court) rematch() bool {
	if c.Votes != c.Humans || bits.OnesCount(uint(c.Humans)) < 2 {
		return false
	}
	c.start()
	return true
}
