#!/usr/bin/env bash
# Host DNS recovery + tailnet host re-enroll — run in the HUMAN terminal.
# Authorized 2026-11-24. Each doas line prompts once; approve it.
set -euo pipefail

echo "== 0. ver estado actual =="
cat /etc/resolv.conf
tailscale status | head -6

echo "== 1. restaurar resolv.conf desde el backup que Tailscale dejó =="
# /etc/resolv.pre-tailscale-backup.conf = ClusterIP Blocky 10.43.174.174 + 9.9.9.9
doas cp /etc/resolv.pre-tailscale-backup.conf /etc/resolv.conf
cat /etc/resolv.conf   # verify: nameserver 10.43.174.174

echo "== 2. impedir que tailscaled vuelva a pisarlo =="
doas tailscale set --accept-dns=false
tailscale debug prefs | grep -i AcceptDNS   # verify: false

echo "== 3. verificar que CoreDNS vuelve a resolver el SRV =="
nslookup -type=SRV _v2-origintunneld._tcp.argotunnel.com 10.43.0.10 | head -8

echo "== 4. reiniciar cloudflared para que reintente el túnel =="
kubectl -n portfolio-site rollout restart deploy/cloudflared
kubectl -n portfolio-site rollout status deploy/cloudflared --timeout=120s

echo "== 5. gate =="
curl -s -m 20 -o /dev/null -w 'public /health -> %{http_code}\n' https://vpn.athanor.fyi/health
