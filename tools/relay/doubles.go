package main

import (
	"crypto/rand"
	"encoding/binary"
	"encoding/json"
	"math/bits"
	"net/http"
	"net/netip"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

// Keep only enough canonical commands for a same-page reconnect. There are
// no player accounts, snapshots or simulation clocks in the relay.
const (
	doublesCapacity = 64
	// Match Lockstep.RULESET and the last index of CommandCodec.FOUR_ACTIONS.
	doublesRuleset   = "31"
	maxDoublesAction = 16
	reconnectTime    = 30 * time.Second
	historySize      = 40 * 120
	commandSize      = 20
	bundleSize       = 5 + 4*commandSize
)

type doublesHub struct {
	admission *relay
	mu        sync.Mutex
	rooms     map[string]*court
}

func newDoubles() *doublesHub {
	return &doublesHub{admission: newRelay(), rooms: make(map[string]*court)}
}

// A ticket belongs to an athlete slot for one match. It is only sent to the
// owner, never to the host, other peers, a URL or a log.
type ticket struct {
	token string
	until time.Time
}

type visitor struct {
	*player
	id       int
	court    *court
	rtt      int
	pending  []message
	slow     bool
	controls bucket
}

// All fields are changed under doublesHub.mu. Writes happen outside the
// mutex in the same bounded per-socket writer used by singles.
type court struct {
	Code     string `json:"code"`
	Host     int    `json:"host"`
	Profiles [4]int `json:"profiles"`
	Humans   int    `json:"humans"`
	CPU      int    `json:"cpu"`
	Ready    int    `json:"ready"`
	Votes    int    `json:"votes"`
	Format   int    `json:"format"`
	Level    int    `json:"level"`
	Lineup   int    `json:"lineup"`
	Round    int    `json:"round"`
	Seed     uint32 `json:"seed"`
	Lead     int    `json:"lead"`
	Frame    uint32 `json:"frame"`
	Swaps    [4]int `json:"swaps"`

	hub     *doublesHub
	players [4]*visitor
	tickets [4]ticket
	history []message
	skip    int
	timer   *time.Timer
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
	c.timer.Stop()
	for i, p := range c.players {
		if p != nil {
			p.court = nil
			c.players[i] = nil
			p.stop <- reason
		}
	}
}

func (p *visitor) queue(msg message) {
	select {
	case p.out <- msg:
	default:
		// Disconnecting from inside a broadcast could interleave a newer
		// roster or frame with the current one. Remove slow readers afterward.
		p.slow = true
	}
}

func (c *court) removeSlow() {
	for i := range c.players {
		if p := c.players[i]; p != nil && p.slow {
			c.leave(p, "Connection too slow", true)
		}
	}
}

func (c *court) announce() {
	for i, p := range c.players {
		if p != nil {
			body, _ := json.Marshal(struct {
				*court
				Slot  int    `json:"slot"`
				Token string `json:"token"`
			}{c, i, c.tickets[i].token})
			p.queue(message{websocket.TextMessage, body})
		}
	}
}

func (c *court) resetLobby() {
	c.Ready = 0
	c.Swaps = [4]int{-1, -1, -1, -1}
	c.announce()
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

func (c *court) rematch() bool {
	if c.Votes != c.Humans || bits.OnesCount(uint(c.Humans)) < 2 {
		return false
	}
	c.start()
	return true
}

// Keep in sync with Roster.Pair. The zero value is the default room lineup.
const (
	men = iota
	mixed
	women
	openLineup
)

// Named players are unique. Default is unassigned and fits either mixed role.
// Same seat byte as roster.gd. Hand flags never affect eligibility.
const identityMask = 15

func validChoice(choice int) bool {
	flags := choice &^ identityMask
	return (flags == 0 || flags == 16 || flags == 32) && choice&identityMask < len(mixedSeats)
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
	// Mixed uses seats 0 and 3 for men, 1 and 2 for women.
	switch c.Lineup {
	case men:
		return mixedSeats[profile]&1 != 0
	case women:
		return mixedSeats[profile]&2 != 0
	case mixed:
		return mixedSeats[profile]&(1<<id) != 0
	default:
		return c.Lineup == openLineup
	}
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
		var code [6]byte
		for {
			rand.Read(code[:])
			for i, n := range code {
				code[i] = alphabet[int(n)%len(alphabet)]
			}
			if h.rooms[string(code[:])] == nil {
				break
			}
		}
		c = &court{hub: h, Code: string(code[:]), Host: 0, Format: 2, Level: 1, Lead: 12}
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
	c.Lead = 12
	var seed [4]byte
	rand.Read(seed[:])
	c.Seed = binary.LittleEndian.Uint32(seed[:]) & 0x7fffffff
	for i, p := range c.players {
		if p == nil {
			c.tickets[i] = ticket{}
			continue
		}
		p.pending = nil
		c.Lead = max(c.Lead, min(32, ((p.rtt+25)*120+999)/1000))
	}
	c.expire(matchTime)
	c.watchdog()
	c.announce()
}

// 120 Hz samples use the same 20-byte layout as Lockstep in Godot, with
// byte 2 reserved for the round so a rematch can reject stale input.
func (c *court) input(p *visitor, msg message) bool {
	b := msg.data
	if c.Round == 0 || len(b) != commandSize || binary.LittleEndian.Uint16(b) != 0x4853 || b[3] != 2 {
		return false
	}
	if b[2] != byte(c.Round) {
		return c.Round > 1 && b[2] == byte(c.Round-1)
	}
	if len(p.pending) >= 64 || binary.LittleEndian.Uint32(b[4:]) != c.Frame+uint32(len(p.pending)) || b[14] > maxDoublesAction || b[15] > 2 {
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
		if frame == c.Frame {
			for _, p := range c.players {
				if p != nil && len(p.pending) == 0 && c.Frame == frame {
					c.leave(p, "Input timeout", true)
				}
			}
		}
		if c.hub.rooms[c.Code] == c {
			c.watchdog()
		}
	})
}

func (h *doublesHub) receive(p *visitor, msg message) bool {
	h.mu.Lock()
	defer h.mu.Unlock()
	c := p.court
	if c == nil {
		return false
	}
	now := time.Now()
	switch {
	case msg.kind == websocket.BinaryMessage:
		if !p.inputs.allow(now, 125, 180) || !c.input(p, msg) {
			c.leave(p, "Invalid doubles input", false)
		}
	case string(msg.data) == "LEAVE":
		c.leave(p, "Left room", false)
	case !p.controls.allow(now, 12, 30):
		c.leave(p, "Too many requests", false)
	default:
		if warning := c.command(p, string(msg.data)); warning != "" {
			p.queue(notice("WARN " + warning))
		}
	}
	c.removeSlow()
	return p.court != nil
}

func (h *doublesHub) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	ip, err := netip.ParseAddr(r.Header.Get("Fly-Client-IP"))
	if err != nil {
		ip = netip.IPv4Unspecified()
	}
	if !h.admission.admit(ip, time.Now()) {
		http.Error(w, "Try later", http.StatusTooManyRequests)
		return
	}
	select {
	case h.admission.slots <- struct{}{}:
		defer func() { <-h.admission.slots }()
	default:
		http.Error(w, "Server busy", http.StatusServiceUnavailable)
		return
	}
	var upgrade websocket.Upgrader
	conn, err := upgrade.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	conn.SetReadLimit(96)
	conn.SetReadDeadline(time.Now().Add(10 * time.Second))
	kind, data, err := conn.ReadMessage()
	if err != nil || kind != websocket.TextMessage {
		fail(conn, "Expected doubles invite")
		conn.Close()
		return
	}
	p := &visitor{player: newPlayer()}
	if reason := h.enter(p, string(data)); reason != "" {
		fail(conn, reason)
		conn.Close()
		return
	}
	conn.SetReadDeadline(time.Now().Add(pongTime))
	conn.SetPongHandler(func(string) error { return conn.SetReadDeadline(time.Now().Add(pongTime)) })
	go p.write(conn)
	for {
		kind, data, err = conn.ReadMessage()
		if err != nil || !h.receive(p, message{kind, data}) {
			break
		}
	}
	h.mu.Lock()
	if p.court != nil {
		c := p.court
		c.leave(p, "Connection closed", true)
		c.removeSlow()
	}
	h.mu.Unlock()
}
