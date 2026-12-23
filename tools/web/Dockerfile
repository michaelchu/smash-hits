FROM golang:1.26-alpine AS relay
WORKDIR /relay
COPY tools/relay/go.mod tools/relay/go.sum ./
RUN go mod download
COPY tools/relay/main.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /rooms .

FROM caddy:2.11.9-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0
COPY tools/web/Caddyfile /etc/caddy/Caddyfile
COPY build/web/ /srv/
WORKDIR /srv
RUN caddy validate --config /etc/caddy/Caddyfile && test -s index.html && test -s game.wasm.gz && test -s game.pck.gz
EXPOSE 8080
COPY --from=relay /rooms /usr/local/bin/rooms
COPY tools/relay/LICENSE.gorilla-websocket /usr/share/licenses/rooms/LICENSE.gorilla-websocket
COPY tools/web/start.sh /usr/local/bin/start.sh
CMD ["/bin/sh", "/usr/local/bin/start.sh"]
