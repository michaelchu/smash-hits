package main

import (
	"time"

	"github.com/gorilla/websocket"
)

func (c *court) resume(p *visitor, token string, frame uint32) string {
	if frame > c.Frame || c.Frame-frame > historySize {
		return "Too far behind to rejoin"
	}
	for i, t := range c.tickets {
		if token != t.token || token == "" {
			continue
		}
		if old := c.players[i]; old != nil {
			// The old transport can remain half-open after a network switch.
			old.court = nil
			old.stop <- "Connection replaced"
			c.skip |= 1 << i
		} else if !time.Now().Before(t.until) {
			return "Rejoin window expired"
		}
		c.tickets[i].until = time.Time{}
		c.attach(p, i)
		c.Ready |= 1 << i
		c.announce()
		for frame < c.Frame {
			n := min(128, c.Frame-frame)
			data := make([]byte, 0, n*bundleSize)
			for range n {
				data = append(data, c.history[frame%historySize].data...)
				frame++
			}
			p.queue(message{websocket.BinaryMessage, data})
		}
		c.removeSlow()
		return ""
	}
	return "Cannot recover this seat"
}

func (c *court) attach(p *visitor, id int) {
	p.id, p.court = id, c
	c.players[id] = p
	c.Humans |= 1 << id
	c.CPU &^= 1 << id
	if c.Host < 0 {
		c.Host = id
	}
}

func (c *court) leave(p *visitor, reason string, reserve bool) {
	id := p.id
	c.players[id] = nil
	p.court = nil
	p.stop <- reason
	c.Humans &^= 1 << id
	c.Votes &^= 1 << id
	c.Ready &^= 1 << id
	if c.Host == id {
		c.Host = -1
		for i, peer := range c.players {
			if peer != nil {
				c.Host = i
				break
			}
		}
	}
	if c.Round == 0 {
		c.Profiles[id] = 0
		c.tickets[id] = ticket{}
		if c.Humans == 0 {
			c.close("Room closed")
			return
		}
		c.resetLobby()
		return
	}
	if reserve {
		c.tickets[id].until = time.Now().Add(reconnectTime)
	} else {
		c.tickets[id] = ticket{}
	}
	c.CPU |= 1 << id
	// A rapid reconnect must still produce a frame with AI ownership so
	// clients agree to hand control back only at the next point boundary.
	c.skip |= 1 << id
	if c.Humans == 0 {
		// Keep the room for the longest surviving ticket, with no frame clock.
		var until time.Time
		for _, t := range c.tickets {
			if t.until.After(until) {
				until = t.until
			}
		}
		if !time.Now().Before(until) {
			c.close("Room closed")
			return
		}
		time.AfterFunc(time.Until(until), func() {
			c.hub.mu.Lock()
			defer c.hub.mu.Unlock()
			if c.hub.rooms[c.Code] == c && c.Humans == 0 {
				for _, t := range c.tickets {
					if time.Now().Before(t.until) {
						return
					}
				}
				c.close("Room expired")
			}
		})
		return
	}
	// A player leaving after everyone else voted must not strand the voters.
	if !c.rematch() {
		c.announce()
		c.flush()
	}
}
