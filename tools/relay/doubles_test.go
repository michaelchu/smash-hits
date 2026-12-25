package main

import (
	"bytes"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

type view struct {
	court
	Slot  int    `json:"slot"`
	Token string `json:"token"`
}

func roster(t *testing.T, conn *websocket.Conn) view {
	t.Helper()
	msg := read(t, conn)
	var s view
	if msg.kind != websocket.TextMessage || json.Unmarshal(msg.data, &s) != nil || len(s.Code) != 6 || s.Token == "" {
		t.Fatal("missing doubles roster or private ticket")
	}
	return s
}

func invite(request string) string {
	return request + " " + doublesRuleset
}

func TestDoublesRuleset(t *testing.T) {
	h := newDoubles()
	for _, request := range []string{"CREATE 0", "JOIN ABCDEF 0", "RESUME ABCDEF token 1 0"} {
		for _, suffix := range []string{"", " 30", " 32", " 33", " 34", " 35", " 36", " 37", " 38", " 39", " 999999"} {
			p := &visitor{player: newPlayer()}
			if reason := h.enter(p, request+suffix); reason != "Incompatible doubles ruleset" || p.court != nil {
				t.Fatalf("accepted or misclassified incompatible request %q: %s", request+suffix, reason)
			}
		}
	}
}

func openCourt(t *testing.T, n int) (string, []*websocket.Conn, []view) {
	t.Helper()
	url := strings.TrimSuffix(testServer(t), "/rooms") + "/doubles"
	first := dial(t, url, invite("CREATE 0"))
	clients := []*websocket.Conn{first}
	current := []view{roster(t, first)}
	for i := 1; i < n; i++ {
		clients = append(clients, dial(t, url, invite("JOIN "+current[0].Code+" 0")))
		current = views(t, clients)
	}
	return url, clients, current
}

func views(t *testing.T, clients []*websocket.Conn) []view {
	t.Helper()
	all := make([]view, len(clients))
	for id, p := range clients {
		all[id] = roster(t, p)
		if all[0].Code != all[id].Code || all[0].Seed != all[id].Seed {
			t.Fatal("peers disagree on room or seed")
		}
	}
	return all
}

func action(t *testing.T, clients []*websocket.Conn, who int, cmd string) []view {
	t.Helper()
	send(t, clients[who], notice(cmd))
	return views(t, clients)
}

func startDoubles(t *testing.T, clients []*websocket.Conn) []view {
	t.Helper()
	for i := range clients {
		action(t, clients, i, "READY")
	}
	state := action(t, clients, 0, "START")
	for _, s := range state {
		if s.Round != 1 || s.CPU^s.Humans != 15 || s.Ready != s.Humans {
			t.Fatal("unconfirmed match start")
		}
	}
	return state
}

func sample(frame uint32, action byte, stamp uint32) message {
	b := make([]byte, commandSize)
	binary.LittleEndian.PutUint16(b, 0x4853)
	b[2] = 1
	b[3] = 2
	binary.LittleEndian.PutUint32(b[4:], frame)
	b[14] = action
	binary.LittleEndian.PutUint32(b[16:], stamp)
	return message{websocket.BinaryMessage, b}
}

func checkBundle(t *testing.T, clients []*websocket.Conn, frame uint32, mask byte) []byte {
	t.Helper()
	var shared []byte
	for _, conn := range clients {
		msg := read(t, conn)
		if msg.kind != websocket.BinaryMessage || len(msg.data) != bundleSize || binary.LittleEndian.Uint32(msg.data) != frame || msg.data[4] != mask {
			t.Fatalf("wrong sequence or active seats, expected frame %d mask %d", frame, mask)
		}
		if shared != nil && !bytes.Equal(msg.data, shared) {
			t.Fatal("peers received different commands")
		}
		shared = msg.data
	}
	return shared
}

func TestDoublesLobby(t *testing.T) {
	url, clients, current := openCourt(t, 1)
	code := current[0].Code
	a := clients[0]
	send(t, a, notice("START"))
	expect(t, a, notice("WARN Invite at least one more player"))
	action(t, clients, 0, "PROFILE 2")
	action(t, clients, 0, "CPU 1")
	clients = append(clients, dial(t, url, invite("JOIN "+code+" 2")))
	b := clients[1]
	current = views(t, clients)
	if current[1].Slot != 2 || current[1].Profiles[2] != 0 || current[0].Humans != 5 || current[0].CPU != 2 {
		t.Fatal("join must skip CPU slot and fall back on duplicate athlete")
	}
	send(t, b, notice("LEVEL 2"))
	expect(t, b, notice("WARN Only the host can change this setting"))
	action(t, clients, 0, "READY")
	action(t, clients, 0, "LINEUP 1")
	send(t, b, notice("PROFILE 7"))
	expect(t, b, notice("WARN Choose an available athlete for this slot"))
	action(t, clients, 1, "PROFILE 8")
	action(t, clients, 0, "LEVEL 2")
	current = action(t, clients, 0, "FORMAT 1")
	if s := current[0]; s.Ready != 0 || s.Lineup != mixed || s.Level != 2 || s.Format != 1 || s.Profiles != [4]int{2, 0, 8, 0} {
		t.Fatal("mixed lobby must clear readiness and preserve legal players")
	}
	send(t, a, notice("START"))
	expect(t, a, notice("WARN All players must be ready"))
	send(t, b, notice("RTT 150"))
	send(t, b, notice("PING 321"))
	expect(t, b, notice("PONG 321"))
	current = startDoubles(t, clients)
	if current[0].Lead != 21 || current[1].Lead != 21 || current[0].CPU != 10 {
		t.Fatal("co-op CPU fill or latency lead")
	}
	expectFailure(t, dial(t, url, invite("JOIN "+code+" 0")), "Match already started")
}

func TestSeatSwitchAndHostMigration(t *testing.T) {
	_, clients, current := openCourt(t, 3)
	old := current[0].Token
	action(t, clients, 0, "LINEUP 3")
	action(t, clients, 0, "PROFILE 3")
	current = action(t, clients, 0, "SEAT 3")
	if current[0].Host != 3 || current[0].Slot != 3 || current[0].Humans != 14 {
		t.Fatal("host moved into open slot")
	}
	current = action(t, clients, 1, "SEAT 3")
	expect(t, clients[1], notice("WARN Swap requested. Ask them to select your seat."))
	if current[0].Swaps[1] != 3 || current[1].Slot != 1 {
		t.Fatal("unilateral swap")
	}
	current = action(t, clients, 0, "SEAT 1")
	if current[0].Token != old || current[1].Token == old || current[0].Profiles[1] != 3 || current[0].Host != 1 || current[1].Slot != 3 || current[0].Swaps[1] != -1 {
		t.Fatal("mutual swap did not preserve profile, ticket and host")
	}
	clients[0].Close()
	rest := views(t, clients[1:])
	if rest[0].Host != 2 || rest[0].Humans != 12 || rest[0].Profiles[1] != 0 {
		t.Fatal("lobby host migration")
	}
}

func TestWireContract(t *testing.T) {
	data, err := os.ReadFile("../../tests/doubles_wire.json")
	if err != nil {
		t.Fatal(err)
	}
	var wire struct {
		Ruleset int
		Actions []string
		Packet  string `json:"last_packet"`
	}
	if err := json.Unmarshal(data, &wire); err != nil {
		t.Fatal(err)
	}
	if fmt.Sprint(wire.Ruleset) != doublesRuleset || len(wire.Actions) != maxDoublesAction+1 || fmt.Sprintf("%x", sample(0, maxDoublesAction, 0).data) != wire.Packet {
		t.Fatal("Doubles wire contract mismatch")
	}
}

func TestFourStreamsAndRematch(t *testing.T) {
	url, clients, state := openCourt(t, 4)
	expectFailure(t, dial(t, url, invite("JOIN "+state[0].Code+" 0")), "Room full")
	startDoubles(t, clients)
	for j := 0; j < 4; j++ {
		for i := 0; i < 3; i++ {
			input := sample(uint32(i), byte(13+j), 77)
			input.data[15] = byte((1 + i) << 2)
			send(t, clients[j], input)
		}
	}
	for i := 0; i < 3; i++ {
		b := checkBundle(t, clients, uint32(i), 15)
		for j := 0; j < 4; j++ {
			if b[5+j*commandSize+15] != byte((1+i)<<2) {
				t.Fatal("lost independent gesture")
			}
			if b[5+j*commandSize+14] != byte(13+j) {
				t.Fatal("incorrect player input order")
			}
		}
	}
	for i := range clients {
		state = action(t, clients, i, "REMATCH")
		if i < 3 && (state[0].Round != 1 || state[0].Votes != 1<<(i+1)-1) {
			t.Fatal("rematch vote lost or started too early")
		}
	}
	if state[0].Round != 2 || state[0].Frame != 0 || state[0].Votes != 0 {
		t.Fatal("round must reset frame and votes")
	}
	for _, p := range clients {
		send(t, p, sample(3, 1, 0))
		next := sample(0, 0, 0)
		next.data[2] = 2
		send(t, p, next)
	}
	checkBundle(t, clients, 0, 15)
}

func TestResumeHistory(t *testing.T) {
	url, clients, _ := openCourt(t, 3)
	state := startDoubles(t, clients)
	code := state[0].Code
	resume := invite("RESUME " + code + " " + state[0].Token + " 1 0")
	clients[0].Close()
	survivors := clients[1:]
	after := views(t, survivors)
	if after[0].Host != 1 || after[0].Humans != 6 || after[0].CPU != 9 {
		t.Fatal("missing handoff to AI")
	}
	var history []byte
	for i := range 130 {
		for _, p := range survivors {
			send(t, p, sample(uint32(i), 1, 0))
		}
		history = append(history, checkBundle(t, survivors, uint32(i), 6)...)
	}
	expectFailure(t, dial(t, url, invite("RESUME "+code+" invalid 1 0")), "Cannot recover this seat")
	clients[0] = dial(t, url, resume)
	updated := views(t, clients)
	if updated[0].Slot != 0 || updated[0].Frame != 130 || updated[0].Host != 1 {
		t.Fatal("restored wrong seat or frame")
	}
	expect(t, clients[0], message{websocket.BinaryMessage, history[:128*bundleSize]})
	expect(t, clients[0], message{websocket.BinaryMessage, history[128*bundleSize:]})
	for _, p := range clients {
		send(t, p, sample(130, 0, 0))
	}
	checkBundle(t, clients, 130, 7)
	send(t, clients[0], notice("LEAVE"))
	views(t, survivors)
	expectFailure(t, dial(t, url, resume), "Cannot recover this seat")
}

func TestQuickReconnectReplacesHalfOpenSocket(t *testing.T) {
	url, clients, _ := openCourt(t, 2)
	state := startDoubles(t, clients)
	old := clients[1]
	send(t, old, sample(0, 1, 0))
	send(t, old, notice("PING 1"))
	expect(t, old, notice("PONG 1"))
	clients[1] = dial(t, url, invite(fmt.Sprintf("RESUME %s %s 1 0", state[1].Code, state[1].Token)))
	expectFailure(t, old, "Connection replaced")
	views(t, clients)
	for i := range 2 {
		for _, p := range clients {
			send(t, p, sample(uint32(i), 0, 0))
		}
		checkBundle(t, clients, uint32(i), []byte{1, 3}[i])
	}
}

func TestExpiredTicketAndOldHistory(t *testing.T) {
	h := newDoubles()
	p := &visitor{player: newPlayer()}
	if h.enter(p, invite("CREATE 0")) != "" {
		t.Fatal("create")
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	c := p.court
	c.start()
	token := c.tickets[0].token
	c.leave(p, "Dropped", true)
	c.tickets[0].until = time.Now().Add(-time.Second)
	if c.resume(&visitor{player: newPlayer()}, token, 0) != "Rejoin window expired" {
		t.Fatal("expired seat accepted")
	}
	c.Frame = historySize + 20
	if c.resume(&visitor{player: newPlayer()}, token, 0) != "Too far behind to rejoin" {
		t.Fatal("out-of-range history accepted")
	}
	c.close("Test complete")
}

func TestDoublesInvalidInputs(t *testing.T) {
	gesture := sample(0, 0, 0)
	gesture.data[15] = (maxGesture + 1) << 2
	for _, bad := range []message{gesture, sample(1, 1, 0), sample(0, 17, 0), sample(0, 18, 0), record(0)} {
		_, clients, _ := openCourt(t, 2)
		startDoubles(t, clients)
		send(t, clients[0], bad)
		expectFailure(t, clients[0], "Invalid doubles input")
		if roster(t, clients[1]).Humans != 2 {
			t.Fatal("bad player still active")
		}
	}
	_, clients, _ := openCourt(t, 2)
	startDoubles(t, clients)
	send(t, clients[0], sample(0, 0, 1))
	send(t, clients[1], sample(0, 0, 2))
	for _, p := range clients {
		expectFailure(t, p, "Doubles match out of sync")
	}
}

func TestRemainingRematchVotes(t *testing.T) {
	_, clients, _ := openCourt(t, 3)
	startDoubles(t, clients)
	action(t, clients, 0, "REMATCH")
	action(t, clients, 1, "REMATCH")
	send(t, clients[2], notice("LEAVE"))
	for _, s := range views(t, clients[:2]) {
		if s.Round != 2 || s.Votes != 0 || s.Humans != 3 || s.CPU != 12 {
			t.Fatal("voters left waiting after departure")
		}
	}
}

func TestProfileEligibility(t *testing.T) {
	for seat := range 4 {
		c := court{}
		if c.suitable(seat, -1) || c.suitable(seat, len(eligibleSeats[mixed])) {
			t.Fatal("out-of-range athlete accepted")
		}
		for profile, mask := range eligibleSeats[mixed] {
			c.Lineup = openLineup
			if !c.suitable(seat, profile) {
				t.Fatalf("open seat %d rejected profile %d", seat, profile)
			}
			for lineup, flag := range map[int]byte{men: 1, women: 2} {
				c.Lineup = lineup
				if c.suitable(seat, profile) != (mask&flag != 0) {
					t.Fatalf("lineup %d seat %d disagrees with roster for profile %d", lineup, seat, profile)
				}
			}
			c.Lineup = mixed
			if c.suitable(seat, profile) != (mask&(1<<seat) != 0) {
				t.Fatalf("mixed seat %d disagrees with roster for profile %d", seat, profile)
			}
			c.Profiles[seat^2] = profile
			if c.suitable(seat, profile) != (profile == 0) {
				t.Fatal("only Classic can be repeated")
			}
			c.Profiles[seat^2] = 0
		}
	}
}

func TestRacketHand(t *testing.T) {
	c := court{Lineup: mixed}
	c.Profiles[0] = 16 | 2
	if c.suitable(3, 32|2) || c.suitable(1, 16|5) || c.suitable(1, 48|1) || c.suitable(1, 257) {
		t.Fatal("hand override bypassed roster constraints")
	}
	if !c.suitable(1, 32|1) || !c.suitable(2, 16) {
		t.Fatal("valid hand rejected")
	}
}

func TestTimeoutStartsOnlyOneNewRound(t *testing.T) {
	h := newDoubles()
	c := &court{hub: h, Code: "review", Round: 1, Votes: 6}
	h.rooms[c.Code] = c
	h.mu.Lock()
	defer h.mu.Unlock()
	for i := 0; i < 3; i++ {
		c.attach(&visitor{player: newPlayer()}, i)
	}
	if c.checkProgress(1, 0) || c.Round != 2 || c.Humans != 6 {
		t.Fatalf("round=%d humans=%04b", c.Round, c.Humans)
	}
	c.close("test complete")
}
