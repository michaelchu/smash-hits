// Smash Hits private rooms live on a single machine. Godot owns all game state.
package main

import (
	"crypto/rand"
	"log"
	"net/http"
	"net/netip"
	"sync"
	"time"

	"github.com/gorilla/websocket"
)

const (
	alphabet  = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
	maxRooms  = 128
	waitTime  = 5 * time.Minute
	matchTime = 2 * time.Hour
	writeTime = 3 * time.Second
	pongTime  = 40 * time.Second
)

type bucket struct {
	last   time.Time
	tokens float64
}

func (b *bucket) allow(now time.Time, rate, burst float64) bool {
	b.tokens = min(burst, b.tokens+now.Sub(b.last).Seconds()*rate)
	b.last = now
	if b.tokens < 1 {
		return false
	}
	b.tokens--
	return true
}

type message struct {
	kind int
	data []byte
}

type player struct {
	room   *room
	peer   *player
	voted  bool
	inputs bucket
	out    chan message
	stop   chan string
}

func newPlayer() *player {
	return &player{out: make(chan message, 128), stop: make(chan string, 1)}
}

type room struct {
	code  string
	host  *player
	timer *time.Timer
}

// One short critical section orders joins, inputs, votes and disconnects.
// Only socket pumps perform I/O. A slow peer cannot block another room.
type relay struct {
	mu       sync.Mutex
	rooms    map[string]*room
	invites  *sync.Map // shared by both modes, keyed by active room code
	visitors map[netip.Addr]*bucket
	slots    chan struct{}
}

func newRelay() *relay {
	return &relay{
		rooms:    make(map[string]*room),
		invites:  new(sync.Map),
		visitors: make(map[netip.Addr]*bucket),
		slots:    make(chan struct{}, 2*maxRooms+16),
	}
}

func (s *relay) admit(addr netip.Addr, now time.Time) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	b := s.visitors[addr]
	if b == nil {
		if len(s.visitors) >= 4096 {
			for ip, entry := range s.visitors {
				if now.Sub(entry.last) > time.Minute {
					delete(s.visitors, ip)
				}
			}
			if len(s.visitors) >= 4096 {
				return false
			}
		}
		b = &bucket{}
		s.visitors[addr] = b
	}
	return b.allow(now, 0.5, 24)
}

func (s *relay) expire(r *room, after time.Duration) *time.Timer {
	return time.AfterFunc(after, func() {
		s.mu.Lock()
		defer s.mu.Unlock()
		// Stop may race with a successful join.
		if r.host.room == r && (after != waitTime || r.host.peer == nil) {
			s.end(r.host, "Room expired")
		}
	})
}

// Caller holds the relay lock. Each room has exactly one terminal event.
func (s *relay) end(p *player, reason string) {
	if p.room == nil {
		return
	}
	delete(s.rooms, p.room.code)
	s.invites.Delete(p.room.code)
	p.room.timer.Stop()
	p.room = nil
	p.stop <- reason
	if other := p.peer; other != nil {
		other.room = nil
		other.stop <- "Opponent disconnected"
	}
}

func (s *relay) send(p *player, msg message) {
	select {
	case p.out <- msg:
	default:
		s.end(p, "Connection too slow")
	}
}

func notice(text string) message { return message{websocket.TextMessage, []byte(text)} }

func (s *relay) enter(p *player, request string) string {
	s.mu.Lock()
	defer s.mu.Unlock()
	switch {
	case request == "CREATE":
		if len(s.rooms) >= maxRooms {
			return "Server full. Try later"
		}
		code := s.reserveCode("singles")
		r := &room{code: code, host: p}
		s.rooms[r.code] = r
		p.room = r
		r.timer = s.expire(r, waitTime)
		s.send(p, notice("ROOM "+r.code))
	case len(request) == 11 && request[:5] == "JOIN ":
		r := s.rooms[request[5:]]
		if r == nil {
			return "Room not found"
		}
		if r.host.peer != nil {
			return "Room full"
		}
		r.timer.Stop()
		r.timer = s.expire(r, matchTime)
		p.room, p.peer, r.host.peer = r, r.host, p
		s.send(r.host, notice("START"))
		s.send(p, notice("START"))
	default:
		return "Invalid room request"
	}
	return ""
}

func (s *relay) receive(p *player, msg message) bool {
	s.mu.Lock()
	defer s.mu.Unlock()
	if p.room == nil {
		return false
	}
	switch {
	case p.peer == nil:
		s.end(p, "Waiting for opponent")
	case !p.inputs.allow(time.Now(), 125, 120):
		// 120 Hz with slack for clock drift, control packets and catch-up.
		s.end(p, "Too many inputs")
	case msg.kind == websocket.BinaryMessage && len(msg.data) == commandSize:
		s.send(p.peer, msg)
	case msg.kind == websocket.TextMessage && string(msg.data) == "REMATCH":
		if !p.voted {
			p.voted = true
			if p.peer.voted {
				p.voted, p.peer.voted = false, false
				s.send(p.peer, notice("AGAIN"))
				s.send(p, notice("AGAIN"))
			} else {
				s.send(p.peer, notice("OFFER"))
			}
		}
	default:
		s.end(p, "Invalid match input")
	}
	return p.room != nil
}

func fail(c *websocket.Conn, reason string) {
	c.SetWriteDeadline(time.Now().Add(writeTime))
	c.WriteMessage(websocket.TextMessage, []byte("ERROR "+reason))
	c.WriteControl(websocket.CloseMessage, websocket.FormatCloseMessage(websocket.CloseNormalClosure, reason), time.Now().Add(writeTime))
}

func (p *player) write(c *websocket.Conn) {
	defer c.Close()
	ping := time.NewTicker(pongTime / 2)
	defer ping.Stop()
	for {
		select {
		case reason := <-p.stop:
			fail(c, reason)
			return
		case <-ping.C:
			if c.WriteControl(websocket.PingMessage, nil, time.Now().Add(writeTime)) != nil {
				return
			}
		case msg := <-p.out:
			c.SetWriteDeadline(time.Now().Add(writeTime))
			if c.WriteMessage(msg.kind, msg.data) != nil {
				return
			}
		}
	}
}

func (s *relay) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	s.accept(w, r, 64, "Expected room request", func(c *websocket.Conn, request string) {
		p := newPlayer()
		if reason := s.enter(p, request); reason != "" {
			fail(c, reason)
			c.Close()
			return
		}
		go p.write(c)
		for {
			kind, data, err := c.ReadMessage()
			if err != nil || !s.receive(p, message{kind, data}) {
				break
			}
		}
		s.mu.Lock()
		s.end(p, "Connection closed")
		s.mu.Unlock()
	})
}

func routes() http.Handler {
	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, _ *http.Request) {
		w.WriteHeader(http.StatusOK)
	})
	singles, doubles := newRelay(), newDoubles()
	doubles.admission.invites = singles.invites
	mux.Handle("/rooms", singles)
	mux.Handle("/doubles", doubles)
	mux.HandleFunc("GET /invites/{code}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Cache-Control", "no-store")
		if !singles.allowRequest(w, r) {
			return
		}
		mode, ok := singles.invites.Load(r.PathValue("code"))
		if !ok {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/plain")
		w.Write([]byte(mode.(string)))
	})
	return mux
}

func main() {
	server := http.Server{Addr: "127.0.0.1:9090", Handler: routes(), ReadHeaderTimeout: 5 * time.Second, IdleTimeout: 30 * time.Second, MaxHeaderBytes: 8192}
	log.Fatal(server.ListenAndServe())
}

func (s *relay) reserveCode(mode string) string {
	var code [6]byte
	for {
		rand.Read(code[:])
		for i, n := range code {
			code[i] = alphabet[int(n)%len(alphabet)]
		}
		if _, taken := s.invites.LoadOrStore(string(code[:]), mode); !taken {
			return string(code[:])
		}
	}
}

func (s *relay) allowRequest(w http.ResponseWriter, r *http.Request) bool {
	ip, err := netip.ParseAddr(r.Header.Get("Fly-Client-IP"))
	if err != nil {
		ip = netip.IPv4Unspecified()
	}
	if !s.admit(ip, time.Now()) {
		http.Error(w, "Try later", http.StatusTooManyRequests)
		return false
	}
	return true
}

func (s *relay) accept(w http.ResponseWriter, r *http.Request, limit int64, invalid string, serve func(*websocket.Conn, string)) {
	// Caddy preserves Host. The default upgrader checks browser Origin
	// against Host and allows native clients without an Origin header.
	if !s.allowRequest(w, r) {
		return
	}
	select {
	case s.slots <- struct{}{}:
		defer func() { <-s.slots }()
	default:
		http.Error(w, "Server busy", http.StatusServiceUnavailable)
		return
	}
	var upgrade websocket.Upgrader
	c, err := upgrade.Upgrade(w, r, nil)
	if err != nil {
		return
	}
	c.SetReadLimit(limit)
	c.SetReadDeadline(time.Now().Add(10 * time.Second))
	kind, data, err := c.ReadMessage()
	if err != nil || kind != websocket.TextMessage {
		fail(c, invalid)
		c.Close()
		return
	}
	c.SetReadDeadline(time.Now().Add(pongTime))
	c.SetPongHandler(func(string) error { return c.SetReadDeadline(time.Now().Add(pongTime)) })
	serve(c, string(data))
}
