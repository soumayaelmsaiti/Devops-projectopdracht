# DevOps projectopdracht: self-hosted setup

Self-hosted omgeving op een ZimaOS-server, publiek bereikbaar via Tailscale Funnel (HTTPS).
Een Caddy-reverse-proxy zet de diensten online onder paden, Authelia zorgt voor SSO.

## Architectuur

```mermaid
flowchart LR
  internet((Internet)) --> funnel[Tailscale Funnel]
  funnel --> caddy[Caddy :8088]
  caddy -->|forward_auth| authelia[Authelia]
  caddy --> info[/info/ statisch]
  caddy --> app[/app/ eigen app]
  caddy --> notes[/notes/ BookStack]
  caddy --> status[/status/ Uptime Kuma]
  caddy --> tools[/tools/ Adminer]
  notes --> db[(notes-db MariaDB)]
  tools --> db
```

Netwerken: `proxy_net` (Caddy + webdiensten) en `app_db_net` (intern, enkel database,
BookStack en Adminer).

## Mapstructuur

| Map                  | Inhoud                                                       |
| -------------------- | ------------------------------------------------------------ |
| `compose/`           | `docker-compose.yml`                                         |
| `proxy/`             | `Caddyfile`                                                  |
| `auth/`              | Authelia-configuratie en gebruikers                          |
| `apps/info-site/`    | statische infopagina                                         |
| `apps/eigen-app/`    | eigen dagplanning-app (statische HTML/CSS/JavaScript, nginx) |
| `scripts/`           | backup, restore-test, cron-installatie                       |
| `.github/workflows/` | CI/CD                                                        |

## Eerste installatie op een lege server

1. Installeer Docker en Tailscale; zet Funnel aan voor poort 8088.
2. `git clone` de repo naar `/DATA/projectDevops/Devops-projectopdracht`.
3. Kopieer `.env.example` naar `.env` en vul sterke waarden in
   (`node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`).
4. Kopieer `backup.env.example` naar `backup.env` en vul in.
5. Start: `docker compose --env-file .env -f compose/docker-compose.yml up -d --build`
6. Plan de backups: `./scripts/install-cron.sh`

## Secrets

`.env` en `backup.env` staan niet in Git. Het restic-wachtwoord staat ook in een wachtwoordmanager.

## Eigen app

De dagplanning bewaart niets op de server: de blokken staan per dag in de browser
(`localStorage`) en de planning start elke dag leeg. Daarom is er geen database of backup
voor nodig.

## Deploy

Een push naar `main` start GitHub Actions: eerst validatie (compose, Caddyfile, shellcheck,
build), daarna uitrol via Tailscale + SSH (`git reset --hard`, `docker compose up -d --build`)
en een smoke test.

## Backup en restore

`scripts/backup.sh` draait elke nacht om 03:00: databasedump + volumes + config naar een
versleutelde restic-repository, lokaal en extern. `scripts/restore-test.sh` zet elke zondag de
laatste backup terug in een testomgeving en vergelijkt die met de live omgeving.
Handmatig terugzetten: `./scripts/restore-test.sh` of `restic restore latest --target <map>`.
