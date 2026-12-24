package main

import (
	"math/bits"
	"strconv"
	"strings"
)

func (c *court) move(p *visitor, to int) string {
	from := p.id
	if to == from {
		c.Swaps[from] = -1
		c.announce()
		return ""
	}
	if c.CPU&(1<<to) != 0 {
		return "Ask the host to open that CPU seat"
	}
	other := c.players[to]
	if other != nil {
		if c.Swaps[to] != from {
			c.Swaps[from] = to
			c.announce()
			return "Swap requested. Ask them to select your seat."
		}
		c.attach(other, from)
	} else {
		c.players[from] = nil
		c.Humans &^= 1 << from
	}
	c.attach(p, to)
	c.Profiles[to], c.Profiles[from] = c.Profiles[from], c.Profiles[to]
	c.tickets[to], c.tickets[from] = c.tickets[from], c.tickets[to]
	if c.Host == from {
		c.Host = to
	} else if c.Host == to {
		c.Host = from
	}
	c.reconcile()
	c.resetLobby()
	return ""
}

func (c *court) command(p *visitor, raw string) string {
	cmd, value, _ := strings.Cut(raw, " ")
	n, valid := number(value, 10000)
	id := p.id
	switch cmd {
	case "PING":
		if _, err := strconv.ParseUint(value, 10, 63); err == nil {
			p.queue(notice("PONG " + value))
		}
		return ""
	case "RTT":
		if valid {
			p.rtt = n
		}
		return ""
	case "REMATCH":
		if c.Round == 0 {
			return "Start a match first"
		}
		c.Votes |= 1 << id
		if !c.rematch() {
			c.announce()
		}
		return ""
	}
	if c.Round != 0 {
		return "Match already started"
	}
	switch cmd {
	case "PROFILE":
		if !valid || !c.suitable(id, n) {
			return "Choose an available athlete for this slot"
		}
		c.Profiles[id] = n
	case "SEAT":
		if !valid || n > 3 {
			return "Invalid seat"
		}
		return c.move(p, n)
	case "READY":
		c.Ready ^= 1 << id
		c.announce()
		return ""
	default:
		if c.Host != id {
			return "Only the host can change this setting"
		}
		switch cmd {
		case "START":
			if bits.OnesCount(uint(c.Humans)) < 2 {
				return "Invite at least one more player"
			}
			if c.Ready != c.Humans {
				return "All players must be ready"
			}
			c.start()
			return ""
		case "CPU":
			if !valid || n > 3 || c.players[n] != nil {
				return "Select an empty slot"
			}
			c.CPU ^= 1 << n
		case "LEVEL", "FORMAT":
			if !valid || n > 2 {
				return "Invalid match setting"
			}
			if cmd == "LEVEL" {
				c.Level = n
			} else {
				c.Format = n
			}
		case "LINEUP":
			if !valid || n > openLineup {
				return "Invalid lineup"
			}
			c.Lineup = n
			c.reconcile()
		default:
			return "Unknown room command"
		}
	}
	c.resetLobby()
	return ""
}
