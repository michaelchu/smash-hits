package main

import (
	"bytes"
	"io"
	"net/http"
	"net/http/httptest"
	"net/netip"
	"strings"
	"testing"
	"time"

	"github.com/gorilla/websocket"
)

func testServer(t *testing.T) string {
	t.Helper()
	s := httptest.NewServer(routes())
	t.Cleanup(s.Close)
	return "ws" + strings.TrimPrefix(s.URL, "http") + "/rooms"
}

func dial(t *testing.T, url, command string) *websocket.Conn {
	t.Helper()
	conn, _, err := websocket.DefaultDialer.Dial(url, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.Close() })
	conn.SetReadDeadline(time.Now().Add(5 * time.Second))
	conn.SetWriteDeadline(time.Now().Add(5 * time.Second))
	send(t, conn, notice(command))
	return conn
}

func send(t *testing.T, conn *websocket.Conn, msg message) {
	t.Helper()
	if err := conn.WriteMessage(msg.kind, msg.data); err != nil {
		t.Fatal(err)
	}
}

func read(t *testing.T, conn *websocket.Conn) message {
	t.Helper()
	kind, data, err := conn.ReadMessage()
	if err != nil {
		t.Fatal(err)
	}
	return message{kind, data}
}

func expect(t *testing.T, conn *websocket.Conn, want message) {
	t.Helper()
	got := read(t, conn)
	if got.kind != want.kind || !bytes.Equal(got.data, want.data) {
		t.Fatalf("got %v, want %v", got, want)
	}
}

func expectFailure(t *testing.T, conn *websocket.Conn, reason string) {
	t.Helper()
	expect(t, conn, notice("ERROR "+reason))
	_, _, err := conn.ReadMessage()
	if close, ok := err.(*websocket.CloseError); !ok || close.Text != reason {
		t.Fatalf("expected close reason %q, got %v", reason, err)
	}
}

func host(t *testing.T, url string) (*websocket.Conn, string) {
	t.Helper()
	conn := dial(t, url, "CREATE")
	msg := read(t, conn)
	code, ok := strings.CutPrefix(string(msg.data), "ROOM ")
	if msg.kind != websocket.TextMessage || !ok || len(code) != 6 || strings.Trim(code, alphabet) != "" {
		t.Fatalf("invalid code %q", code)
	}
	return conn, code
}

func pair(t *testing.T, url string) (*websocket.Conn, *websocket.Conn, string) {
	t.Helper()
	a, code := host(t, url)
	b := dial(t, url, "JOIN "+code)
	expect(t, a, notice("START"))
	expect(t, b, notice("START"))
	return a, b, code
}

func record(n byte) message {
	return message{websocket.BinaryMessage, bytes.Repeat([]byte{n}, 20)}
}

func TestPrivateRooms(t *testing.T) {
	url := testServer(t)
	a, b, code := pair(t, url)
	c, d, _ := pair(t, url)
	expectFailure(t, dial(t, url, "JOIN "+code), "Room full")
	for i := byte(0); i < 32; i++ {
		send(t, a, record(i))
		send(t, b, record(50+i))
		send(t, c, record(100+i))
	}
	for i := byte(0); i < 32; i++ {
		expect(t, b, record(i))
		expect(t, a, record(50+i))
		expect(t, d, record(100+i))
	}
	a.Close()
	expectFailure(t, b, "Opponent disconnected")
	expectFailure(t, dial(t, url, "JOIN "+code), "Room not found")
	send(t, d, record(222))
	expect(t, c, record(222))
}

func TestRematchBarrier(t *testing.T) {
	a, b, _ := pair(t, testServer(t))
	for i := 0; i < 3; i++ {
		send(t, a, notice("REMATCH"))
		send(t, a, notice("REMATCH"))
		send(t, a, record(1))
		expect(t, b, notice("OFFER"))
		expect(t, b, record(1))
		// A late input must arrive before the new round's handshake.
		send(t, b, record(2))
		send(t, b, notice("REMATCH"))
		send(t, b, record(3))
		expect(t, a, record(2))
		expect(t, a, notice("AGAIN"))
		expect(t, b, notice("AGAIN"))
		expect(t, a, record(3))
		a, b = b, a
	}
}

func TestProtocolErrors(t *testing.T) {
	url := testServer(t)
	expectFailure(t, dial(t, url, "JOIN 000000"), "Room not found")
	expectFailure(t, dial(t, url, "START"), "Invalid room request")
	h, _ := host(t, url)
	send(t, h, record(0))
	expectFailure(t, h, "Waiting for opponent")
	for _, bad := range []message{notice("AGAIN"), notice("12345678901234567890"), {websocket.BinaryMessage, []byte{0}}} {
		a, b, _ := pair(t, url)
		send(t, b, bad)
		expectFailure(t, b, "Invalid match input")
		expectFailure(t, a, "Opponent disconnected")
	}
}

func TestOrigin(t *testing.T) {
	url := testServer(t)
	conn, response, err := websocket.DefaultDialer.Dial(url, http.Header{"Origin": {"https://other.example"}})
	if err == nil || response == nil || response.StatusCode != http.StatusForbidden {
		t.Fatalf("foreign origin accepted or invalid response: %v", err)
	}
	origin := "http" + strings.TrimSuffix(strings.TrimPrefix(url, "ws"), "/rooms")
	conn, _, err = websocket.DefaultDialer.Dial(url, http.Header{"Origin": {origin}})
	if err != nil {
		t.Fatal(err)
	}
	conn.Close()
}

func TestAdmissionAndCapacity(t *testing.T) {
	s := newRelay()
	addr := netip.MustParseAddr("127.0.0.1")
	now := time.Now()
	for i := 0; i < 24; i++ {
		if !s.admit(addr, now) {
			t.Fatal("rejected initial burst")
		}
	}
	if s.admit(addr, now) || !s.admit(addr, now.Add(2*time.Second)) {
		t.Fatal("admission limit or refill failed")
	}
	for i := 0; i < maxRooms; i++ {
		p := newPlayer()
		if err := s.enter(p, "CREATE"); err != "" {
			t.Fatal(err)
		}
		t.Cleanup(func() { s.mu.Lock(); defer s.mu.Unlock(); s.end(p, "Done") })
	}
	if s.enter(newPlayer(), "CREATE") == "" {
		t.Fatal("accepted excess room")
	}
}

func TestSlowReceiver(t *testing.T) {
	s := newRelay()
	a, b := newPlayer(), newPlayer()
	s.enter(a, "CREATE")
	s.enter(b, "JOIN "+a.room.code)
	for len(b.out) < cap(b.out) {
		b.out <- record(1)
	}
	if s.receive(a, record(2)) || len(s.rooms) != 0 {
		t.Fatal("slow receiver left active")
	}
	if <-b.stop != "Connection too slow" {
		t.Fatal("wrong disconnect reason")
	}
}

func TestHealth(t *testing.T) {
	w := httptest.NewRecorder()
	routes().ServeHTTP(w, httptest.NewRequest("GET", "/healthz", nil))
	if w.Code != http.StatusOK {
		t.Fatalf("got status %d", w.Code)
	}
}

func TestRoomExpires(t *testing.T) {
	s := newRelay()
	a := newPlayer()
	s.enter(a, "CREATE")
	s.mu.Lock()
	a.room.timer.Stop()
	a.room.timer = s.expire(a.room, time.Millisecond)
	s.mu.Unlock()
	select {
	case msg := <-a.stop:
		if msg != "Room expired" {
			t.Fatal(msg)
		}
	case <-time.After(time.Second):
		t.Fatal("room did not expire")
	}
}

func TestSimultaneousJoin(t *testing.T) {
	s := newRelay()
	a := newPlayer()
	s.enter(a, "CREATE")
	code := a.room.code
	start := make(chan struct{})
	answers := make(chan string, 8)
	for i := 0; i < cap(answers); i++ {
		go func() {
			<-start
			answers <- s.enter(newPlayer(), "JOIN "+code)
		}()
	}
	close(start)
	accepted := 0
	for i := 0; i < cap(answers); i++ {
		switch result := <-answers; result {
		case "":
			accepted++
		case "Room full":
		default:
			t.Fatalf("unexpected join result: %s", result)
		}
	}
	if accepted != 1 {
		t.Fatalf("%d guests accepted", accepted)
	}
	s.mu.Lock()
	s.end(a, "Done")
	s.mu.Unlock()
}

func TestInviteLookup(t *testing.T) {
	url := testServer(t)
	root := strings.TrimSuffix(url, "/rooms")
	a, code := host(t, url)
	b := dial(t, root+"/doubles", invite("CREATE 0"))
	other := roster(t, b).Code
	lookup := func(code string) string {
		t.Helper()
		res, err := http.Get("http" + strings.TrimPrefix(root, "ws") + "/invites/" + code)
		if err != nil {
			t.Fatal(err)
		}
		defer res.Body.Close()
		if res.Header.Get("Cache-Control") != "no-store" {
			t.Fatal("lookup should not be cached")
		}
		if res.StatusCode == 404 {
			return ""
		}
		body, err := io.ReadAll(res.Body)
		if err != nil || res.StatusCode != 200 {
			t.Fatal(res.Status, err)
		}
		return string(body)
	}
	if code == other || lookup(code) != "singles" || lookup(other) != "doubles" {
		t.Fatal("invite mode mismatch")
	}
	a.Close()
	b.Close()
	for range 20 {
		if lookup(code) == "" && lookup(other) == "" {
			return
		}
		time.Sleep(10 * time.Millisecond)
	}
	t.Fatal("closed rooms still listed")
}
