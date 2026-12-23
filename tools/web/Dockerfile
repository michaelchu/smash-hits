FROM caddy:2.11.9-alpine@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0
COPY tools/web/Caddyfile /etc/caddy/Caddyfile
COPY build/web/ /srv/
WORKDIR /srv
RUN caddy validate --config /etc/caddy/Caddyfile && test -s index.html && test -s game.wasm.gz && test -s game.pck.gz
EXPOSE 8080
