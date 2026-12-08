# n8n on a small VPS — npm install notes

A minimal, license-clean way to run your own n8n: your server, your
credentials, your workflows. Written for a small Linux VPS (1–2 GB RAM).
Always check n8n's current documentation for the supported Node.js
version before installing — requirements move between releases.

> Prefer Docker? n8n's docs cover it well. This note is the npm route,
> which is handy on tiny VPS plans where you want one less moving part.

## 0. Before you start

- A Linux VPS you control, with SSH access and a non-root user with sudo.
- A domain or subdomain pointing at the VPS if you need public webhooks
  (recommended). Without one, webhooks only work via a tunnel or from
  inside your network.
- Decide your secrets story now: n8n encrypts stored credentials with an
  encryption key. If you lose that key, stored credentials are gone.
  Back it up somewhere that is not only on this VPS.

## 1. Install Node.js (LTS) and n8n

```bash
# Node.js LTS via your distro or NodeSource — verify the version n8n
# currently requires in the n8n docs, then:
node --version
npm --version

# Install n8n globally for the service user (create one first if needed):
sudo useradd --system --create-home --shell /usr/sbin/nologin n8n || true
sudo -u n8n npm install -g n8n   # or: npm install -g n8n under that user

n8n --version
```

Notes:

- Install as the same user that will run the service, so file ownership
  stays boring and correct.
- Re-running the install command upgrades in place; back up first
  (step 5).

## 2. Configure with environment variables

Keep config in an env file with tight permissions, not in shell history:

```bash
sudo install -d -m 700 -o n8n -g n8n /home/n8n/.n8n
sudo -u n8n tee /home/n8n/n8n.env >/dev/null <<'EOF'
# Replace every placeholder. Never commit this file anywhere.
N8N_HOST=n8n.example.com
N8N_PORT=5678
N8N_PROTOCOL=https
WEBHOOK_URL=https://n8n.example.com/
N8N_ENCRYPTION_KEY=replace-with-a-long-random-string-you-backed-up
GENERIC_TIMEZONE=UTC

# Small-VPS memory and storage hygiene:
NODE_OPTIONS=--max-old-space-size=512
EXECUTIONS_DATA_PRUNE=true
EXECUTIONS_DATA_MAX_AGE=168
EOF
sudo chmod 600 /home/n8n/n8n.env
```

Why these:

- `WEBHOOK_URL` must be the public URL, or webhook triggers hand out
  localhost links that nothing can reach.
- `N8N_ENCRYPTION_KEY`: set it explicitly and back it up. If unset, n8n
  generates one in `~/.n8n` — fine, but then that folder *is* your key
  backup. Either way, know where your key lives.
- `NODE_OPTIONS=--max-old-space-size=512` caps Node's heap so a heavy
  execution fails visibly instead of taking the whole box down. Tune to
  your RAM: roughly half of total RAM is a sane start.
- Execution pruning keeps the SQLite database from growing forever on a
  small disk. `EXECUTIONS_DATA_MAX_AGE=168` keeps a week of history.

## 3. Run it as a systemd service

```ini
# /etc/systemd/system/n8n.service
[Unit]
Description=n8n
After=network.target

[Service]
Type=simple
User=n8n
EnvironmentFile=/home/n8n/n8n.env
ExecStart=/usr/local/bin/n8n start
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
```

Adjust `ExecStart` to your `which n8n`. Then:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now n8n
systemctl status n8n
journalctl -u n8n -f   # watch first boot
```

n8n now listens on `127.0.0.1:5678` (via the reverse proxy in step 4,
the public side is HTTPS). Create the owner account on first visit —
that account is yours; nobody else should ever need its password.

## 4. Put HTTPS in front (reverse proxy)

Use Caddy, nginx, or your host's equivalent. Caddy is the shortest path:

```
# Caddyfile
n8n.example.com {
    reverse_proxy 127.0.0.1:5678
}
```

Keep port 5678 closed to the public internet (firewall it); only the
proxy should reach it. Webhooks need the public HTTPS URL — that is
what `WEBHOOK_URL` above is for.

## 5. Backups (do this before you build anything important)

Back up, on a schedule, off the VPS:

- `/home/n8n/.n8n/` — database (workflows, credentials, executions).
- `/home/n8n/n8n.env` — including the encryption key. Store this copy
  encrypted or in a password manager, never in a public repo.

Test a restore once: stop n8n, copy the folder back on a scratch
install, start, confirm workflows and credentials open. A backup you
have never restored is a hope, not a backup.

Also export important workflows as JSON from the UI after big changes —
plain files survive every database mishap.

## 6. Memory notes for small VPS plans

- **1 GB RAM:** workable for light workflows. Keep
  `--max-old-space-size` near 512, prune executions, and add swap
  (1–2 GB) so a spike degrades instead of OOM-killing n8n.
- **2 GB RAM:** comfortable for typical webhook + API workflows.
- Watch the real usage: `systemctl status n8n` and `free -m` after a
  busy day tell you more than any sizing table.
- Long-running or memory-heavy nodes (big file transforms, large HTTP
  payloads) are what actually eat RAM — split those workflows or move
  the heavy step to a dedicated API.

## 7. Updates

```bash
# 1. Back up ~/.n8n and n8n.env (step 5).
# 2. Read the n8n release notes for breaking changes.
sudo -u n8n npm install -g n8n@latest
sudo systemctl restart n8n
journalctl -u n8n -n 100
```

Pin a version (`n8n@x.y.z`) if an update ever surprises you; upgrade on
your schedule, not the calendar's.

## 8. First-workflow sanity checks

- [ ] Editor loads over HTTPS; owner account created by you.
- [ ] A manual-trigger workflow runs and shows execution history.
- [ ] A webhook workflow's production URL is reachable from outside
      (test with `curl` from another machine).
- [ ] The same webhook sent twice behaves the way you intend (see the
      duplicate test in `agent-loop-smoke.py`).
- [ ] Backup taken *after* these checks pass.

---

*This note is a starting point, not a substitute for n8n's own docs.
If you'd like this set up and verified for you — install, HTTPS,
webhook test, backup test — that's package A/B in the
[service menu](../README.md).*
