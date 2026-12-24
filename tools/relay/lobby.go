package main

import (
	"crypto/rand"
	"strconv"
	"strings"
)

// Keep in sync with Roster.Pair. The zero value is the default room lineup.
const (
	men = iota
	mixed
	women
	openLineup
)

// Named players are unique. Default is unassigned and fits either mixed role.
// Same seat byte as roster.gd. Hand flags never affect eligibility.

func validChoice(choice int) bool {
	flags := choice &^ identityMask
	return (flags == 0 || flags == leftFlag || flags == rightFlag) && choice&identityMask < len(eligibleSeats[mixed])
}

func (c *court) suitable(id, profile int) bool {
	if !validChoice(profile) {
		return false
	}
	profile &= identityMask
	if profile == 0 {
		return true
	}
	for i, other := range c.Profiles {
		if id != i && other&identityMask == profile {
			return false
		}
	}
	return c.Lineup >= 0 && c.Lineup < len(eligibleSeats) && eligibleSeats[c.Lineup][profile]&(1<<id) != 0
}

func (c *court) reconcile() {
	for id, profile := range c.Profiles {
		if !c.suitable(id, profile) {
			c.Profiles[id] = 0
		}
	}
}

func number(raw string, limit int) (int, bool) {
	n, err := strconv.Atoi(raw)
	return n, err == nil && n >= 0 && n <= limit
}

func (h *doublesHub) enter(p *visitor, text string) string {
	h.mu.Lock()
	defer h.mu.Unlock()
	args := strings.Fields(text)
	if len(args) < 2 || args[len(args)-1] != doublesRuleset {
		return "Incompatible doubles ruleset"
	}
	args = args[:len(args)-1]
	if len(args) == 5 && args[0] == "RESUME" {
		c := h.rooms[args[1]]
		round, rok := number(args[3], 1<<30)
		frame, fok := number(args[4], 1<<30)
		if c == nil || !rok || !fok || c.Round == 0 || round != c.Round {
			return "Match is no longer available"
		}
		return c.resume(p, args[2], uint32(frame))
	}
	create := len(args) == 2 && args[0] == "CREATE"
	if !create && !(len(args) == 3 && args[0] == "JOIN") {
		return "Invalid doubles invite"
	}
	profile, ok := number(args[len(args)-1], 255)
	if !ok || !validChoice(profile) {
		return "Invalid athlete"
	}
	var c *court
	if create {
		if len(h.rooms) >= doublesCapacity {
			return "Doubles rooms are full"
		}
		code := h.admission.reserveCode("doubles")
		c = &court{hub: h, Code: code, Host: 0, Format: 2, Level: 1, Lead: 12}
		h.rooms[c.Code] = c
		c.expire(waitTime)
	} else {
		c = h.rooms[args[1]]
		if c == nil {
			return "Doubles room not found"
		}
		if c.Round != 0 {
			return "Match already started"
		}
	}
	for id, other := range c.players {
		if other == nil && c.CPU&(1<<id) == 0 {
			c.attach(p, id)
			c.tickets[id] = ticket{token: rand.Text()}
			if c.suitable(id, profile) {
				c.Profiles[id] = profile
			}
			c.resetLobby()
			c.removeSlow()
			return ""
		}
	}
	return "Room full"
}

func (c *court) resetLobby() {
	c.Ready = 0
	c.Swaps = [4]int{-1, -1, -1, -1}
	c.announce()
}
