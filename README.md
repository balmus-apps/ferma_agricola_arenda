# Arenda – Ferma

Aplicație de evidență a terenurilor arendate: terenuri (tarla/parcelă/suprafață), contracte,
arendatori și plata arendei pe ani (bani / ulei / cereale / floarea-soarelui).

- **Backend:** [PocketBase](https://pocketbase.io) (Go, SQLite, API REST + auth generate automat)
- **Frontend:** PWA (HTML/JS simplu) în `pb_public/`, servit chiar de PocketBase; se poate instala
  pe Android/iPhone și merge offline, cu sincronizare când revine conexiunea
- **Schema bazei de date + datele inițiale:** `pb_migrations/` (aplicate automat la pornire)

## Pornire cu Docker
```bash
cp .env.example .env          # opțional: versiune PocketBase / port
docker compose up -d --build
docker compose exec arenda /pb/pocketbase superuser upsert admin@exemplu.ro "ParolaLunga123!" --dir=/pb/pb_data
```
- Aplicația: `http://127.0.0.1:8090` · Admin: `http://127.0.0.1:8090/_/`
- Utilizatorii aplicației se creează din admin → colecția **users** → New record (bifat *verified*).
- Detalii pentru server (subdomeniu, HTTPS, backup): vezi **DEPLOY.md**.

## Pornire fără Docker (Windows, pentru test)
Pune `pocketbase.exe` (de pe pocketbase.io) în folder și rulează:
```
pocketbase.exe serve --http=127.0.0.1:8090
pocketbase.exe superuser upsert admin@exemplu.ro "ParolaLunga123!"
```

## Structură
| Cale | Ce conține |
|---|---|
| `pb_public/index.html` | toată aplicația (ecrane, logică, sincronizare) |
| `pb_public/sw.js`, `manifest.json` | instalare ca aplicație + funcționare offline |
| `pb_migrations/1733200000_init_schema.js` | colecțiile: titulari, persoane, tarlale, contracte, terenuri, tarife, plati |
| `pb_migrations/1733200001_seed_date.js` | datele inițiale din Excel (se încarcă doar dacă baza e goală) |
| `tools/` | scripturile care transformă Excelul în migrația de date |
| `pb_data/` | baza de date (NU se pune pe git) |

> ⚠️ `pb_migrations/1733200001_seed_date.js` conține nume de persoane și date despre terenuri.
> Repository-ul trebuie să fie **privat**.
