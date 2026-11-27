# Tor no es para torrent: no transporta UDP y usarte la red hace daño

**Qué creíamos (o intuíamos sin haberlo escrito):** que Tor era "el"
camino anónimo para todo, incluido el torrenting, y que bastaba con
apuntar el cliente al SOCKS del daemon.

**Qué es en realidad:** la red Tor solo transporta TCP (las celdas no
llevan UDP; torsocks directamente lo bloquea). El DHT de BitTorrent, el
uTP/QUIC y buena parte del discovery de peers son UDP: por Tor no salen,
y forzarlos es fuga por otro path o fallo silencioso. Además los exits
públicos bloquean/abusan el BitTorrent por forma: alto ancho de banda
sobre relays de voluntarios + torrents atados a una identidad visible en
el swarm = anonimato roto y daño a la red común. Por eso el plano
correcto es Tor para TCP sensible por compartimento, VPN (acá AirVPN por
WireGuard en gluetun) para el tráfico torrent.

**Cómo darse cuenta en 20 segundos:** `torsocks` + cualquier handshake
UDP falla; el man de torsocks lo dice explícito (bloquea UDP). Y en el
repo: el plano torrent es gluetun+qBit (`apps/media/qbittorrent`, kill
switch, `FIREWALL_OUTBOUND_SUBNETS`), nunca el daemon Tor — no hay ni un
`SocksPort` en ese camino.

**Por qué importa en este repo:** AirVPN es el camino declarado para
torrentear (ver `docs/guides/airvpn-hummingbird-check.md` + slice
`odd/tasks/airvpn-prep.md`: WireGuard handshake verificado, puertos a
reservar en Client Area `/ports/` — no hay API). Nada de lo hecho cambia:
el egress HTTP/SOCKS (gost) es para metadata de los arrs (TCP/443), el
torrent va por el túnel L3 con kill-switch y port-forward de AirVPN. Dos
planos, dos herramientas, cero mezcla.
