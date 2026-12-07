# Deploy pe server (Docker + subdomeniu + HTTPS)

## 1. Clonare și pornire
```bash
git clone <repo> ferma-arenda && cd ferma-arenda
cp .env.example .env            # dacă portul 8090 e ocupat, schimbă ARENDA_PORT
docker compose up -d --build
docker compose logs -f arenda   # trebuie să apară "Server started at http://0.0.0.0:8090"
```
La prima pornire se creează baza în `./pb_data` și se aplică migrațiile (schemă + date inițiale).

## 2. Cont de administrator
```bash
docker compose exec arenda /pb/pocketbase superuser upsert <email> "<parola>" --dir=/pb/pb_data
```

## 3. Subdomeniu + HTTPS (reverse proxy către 127.0.0.1:8090)

**nginx** (+ certbot pentru certificat):
```nginx
server {
    server_name ferma.exemplu.ro;
    client_max_body_size 10M;
    location / {
        proxy_pass http://127.0.0.1:8090;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header Connection '';      # pentru realtime (SSE)
        proxy_buffering off;
        proxy_read_timeout 360s;
    }
}
```
`sudo certbot --nginx -d ferma.exemplu.ro`

**Caddy** (HTTPS automat):
```
ferma.exemplu.ro {
    reverse_proxy 127.0.0.1:8090
}
```

Dacă pe server rulează Traefik, se pot adăuga label-uri în `docker-compose.yml` în locul portului.

## 4. Update la o versiune nouă
```bash
git pull && docker compose up -d --build
```
Datele din `./pb_data` rămân neatinse; migrațiile noi se aplică automat.

## 5. Backup
Toate datele sunt în `./pb_data` (SQLite). Variante:
- din admin: **Settings → Backups** (backup automat programat, opțional către S3)
- sau un cron pe server:
```bash
0 3 * * * cd /cale/ferma-arenda && tar czf /backup/arenda-$(date +\%F).tgz pb_data
```

## Resurse
~30–50 MB RAM, CPU neglijabil, câțiva MB pe disc.
