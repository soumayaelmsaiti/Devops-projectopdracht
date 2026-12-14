# DevOps projectopdracht: self-hosted setup

# DevOps projectopdracht: self-hosted setup

Self-hosted omgeving op een ZimaOS-server, publiek bereikbaar via Tailscale Funnel (HTTPS).
Een Caddy-reverse-proxy zet de diensten online onder paden en Authelia zorgt voor centrale authenticatie (SSO) over alle diensten.

URL: https://zimaos.tail98936c.ts.net/info/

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

## Eigen app

De dagplanning bewaart niets op de server: de blokken staan per dag in de browser
(`localStorage`) en de planning start elke dag leeg. Daarom is er geen database of backup
voor nodig.

## Secrets en configuratie

De echte waarden staan nooit in Git. Voorbeeldbestanden met placeholders staan in de repo:

| Bestand      | Voorbeeld            | Waar het staat                     |
| ------------ | -------------------- | ---------------------------------- |
| `.env`       | `.env.example`       | op de server, hoofdmap van de repo |
| `backup.env` | `backup.env.example` | op de server, hoofdmap van de repo |

Alle geheimen genereer je met:
`node -e "console.log(require('crypto').randomBytes(48).toString('base64url'))"`
`APP_KEY` (BookStack) is `base64:` gevolgd door de uitvoer van `openssl rand -base64 32`.

GitHub Actions secrets (repo, Settings, Secrets and variables, Actions):

| Naam             | Betekenis                          |
| ---------------- | ---------------------------------- |
| `TS_AUTHKEY`     | Tailscale-authkey voor de pipeline |
| `ZIMAOS_HOST`    | Tailscale-naam of IP van de server |
| `ZIMAOS_USER`    | SSH-gebruiker                      |
| `ZIMAOS_SSH_KEY` | private SSH-sleutel                |
| `ZIMAOS_PORT`    | SSH-poort                          |

## Manuele stappen (eenmalig)

1. Tailscale installeren op de server en Funnel aanzetten
   (workflow _Funnel aan of uit_ of `tailscale funnel --bg 8088`).
2. Repo klonen, `.env` en `backup.env` aanmaken uit de voorbeeldbestanden.
3. Eerste start: `docker compose --env-file .env -f compose/docker-compose.yml up -d --build`.
4. Authelia-gebruikers toevoegen in `auth/users_database.yml`. Hash maken met:
   `docker run --rm authelia/authelia:4.39.28 authelia crypto hash generate argon2 --password '<wachtwoord>'`
5. BookStack: inloggen met de standaardgegevens van de installatie en meteen een nieuw wachtwoord instellen.
6. Uptime Kuma: bij het eerste bezoek aan `/status/` een beheerdersaccount aanmaken en monitors toevoegen.
7. Backups plannen met `./scripts/install-cron.sh` en één keer `./scripts/restore-test.sh` draaien.

De inloggegevens voor de beoordeling staan in de inzending, niet in deze repo.

## Deploy

Een push naar `main` start GitHub Actions: eerst validatie (compose, Caddyfile, shellcheck,
build), daarna uitrol via Tailscale + SSH (`git reset --hard`, `docker compose up -d --build`)
en een smoke test.

## Backup en restore

`scripts/backup.sh` draait elke nacht om 03:00: databasedump + volumes + config naar een
versleutelde restic-repository, lokaal en extern. `scripts/restore-test.sh` zet elke zondag de
laatste backup terug in een testomgeving en vergelijkt die met de live omgeving.
Handmatig terugzetten: `./scripts/restore-test.sh` of `restic restore latest --target <map>`.
