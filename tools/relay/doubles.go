package main

import (
	"encoding/json"

	"net/http"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

// Keep only enough canonical commands for a same-page reconnect. There are
// no player accounts, snapshots or simulation clocks in the relay.
const (
	doublesCapacity = 64
	reconnectTime   = 30 * time.Second
	historySize     = 40 * tickRate
	bundleSize      = 5 + 4*commandSize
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
	h.admission.accept(w, r, 96, "Expected doubles invite", func(c *websocket.Conn, request string) {
		p := &visitor{player: newPlayer()}
		if reason := h.enter(p, request); reason != "" {
			fail(c, reason)
			c.Close()
			return
		}
		go p.write(c)
		for {
			kind, data, err := c.ReadMessage()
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
	})
}
