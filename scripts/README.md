# Operations scripts

Small Bash scripts used to run the portfolio on a server. All of them use `set -euo pipefail`, print what they do and return meaningful exit codes, so they can be used from cron, Jenkins or other scripts.

| Script | What it does | Exit codes |
|---|---|---|
| `healthcheck.sh` | Checks that a URL returns the expected HTTP status, with retries | 0 healthy, 1 wrong status, 2 unreachable, 3 bad usage |
| `deploy.sh` | Pulls the latest commit, rebuilds the containers, checks health, **rolls back** if the check fails | 0 deployed, 1 rolled back, 2 rollback failed, 3 bad setup |
| `backup_db.sh` | Dumps a PostgreSQL database from a Compose service, verifies the archive, removes old backups | 0 ok, 1 failed, 3 bad usage |
| `analyze_logs.sh` | Summarizes Caddy JSON access logs (status classes, top paths and IPs, slowest requests, 5xx share) | 0 ok, 1 too many 5xx, 3 bad usage |

## Examples

```bash
# Is the site up? (3 attempts, 5 seconds apart)
scripts/healthcheck.sh -u https://alesspy.click/health -r 3 -d 5; echo "exit code: $?"

# Deploy on the server
HEALTH_URL=https://alesspy.click/health scripts/deploy.sh

# Back up the PostgreSQL database of the device-config-registry project (run in that project's folder)
scripts/backup_db.sh -f docker-compose.yml -s db -u registry -d registry -o ./backups -k 7

# Analyze the last access logs; exit code 1 if more than 5% of responses are 5xx
docker compose -f docker-compose.prod.yml logs --no-log-prefix caddy | scripts/analyze_logs.sh -n 5 -e 5
```

`analyze_logs.sh` needs `jq` (`sudo apt-get install -y jq`) and the access-log block in the `Caddyfile`:

```
alesspy.click, www.alesspy.click {
    log {
        output stdout
        format json
    }
    reverse_proxy web:8000
}
```

## Running them regularly (cron on the server)

```cron
# every 5 minutes: check the site, write failures to a log
*/5 * * * * /home/ubuntu/Portfolio/scripts/healthcheck.sh -u https://alesspy.click/health -r 3 -d 5 >> /home/ubuntu/healthcheck.log 2>&1
# every night at 03:00: database backup
0 3 * * * cd /home/ubuntu/device-config-registry && scripts/backup_db.sh >> /home/ubuntu/backup.log 2>&1
```

A health check that runs on the same machine cannot report that the machine itself is down; for that, run it from another computer or use an external uptime monitor.

## Restoring a backup

```bash
gunzip -c backups/registry_20260101T030000Z.sql.gz | docker compose exec -T db psql -U registry -d registry
```
Test a restore on a copy first; a backup that was never restored is only a hope.

## Notes

- Scripts must be executable on Linux: `git add --chmod=+x scripts/*.sh` (needed when committing from Windows). `.gitattributes` keeps Unix line endings.
- `deploy.sh` expects a clean working tree on the server and uses `git reset --hard` for the rollback, so never edit files on the server by hand.
- Tested locally with fake `docker` commands and a local HTTP server (success, rollback, failed rollback, bad setup); not yet run against the real server.
