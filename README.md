# Water Supply Management System
FastAPI, PostgreSQL and Jinja. All data is made up.

**Live demo:** ADD_LINK (the first load can take about a minute)

Password for every demo login: `demo1234`

| Username | Roles |
|---|---|
| `demo_admin` | data_admin |
| `demo_entry` | data_entry |
| `demo_analyst` | analyst, plant_supervisor |

Deletion is not available and the data resets nightly.

<<<<<<< HEAD
=======
## Deploy
1. Create a Neon project. Using its direct (not pooled) owner URL, run `db/create_api_user.sql` (set a password first, do not commit it), then `psql "OWNER_URL" --single-transaction -f db/reset.sql`.
2. On Render, create a web service from this repo.
   - Build: `pip install -r requirements.txt`
   - Start: `uvicorn app.main:app --host 0.0.0.0 --port $PORT --forwarded-allow-ips='*'`
   - Variables: `DATABASE_URL` (api_user, `sslmode=require`), `SECRET_KEY` (long random text), `DEMO_MODE=1`
3. In GitHub, add the secret `OWNER_DATABASE_URL`, then run the reset workflow once from the Actions tab.
>>>>>>> 31cc8af (connecting database)
