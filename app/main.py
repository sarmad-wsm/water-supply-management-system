import logging
from fastapi import FastAPI, Depends, Request
from fastapi.staticfiles import StaticFiles
from .routers import auth as auth_router
from .auth import current_user
from .db import fetch_one
from .templating import templates
from app.routers import deliveries
from app.routers import production
from app.routers import reports
from app.routers import payments
from .routers import admin
from app.routers import lookups
from app.routers import audit
from app.routers import customers


app = FastAPI(title="Water Supply Admin")
from .demo_guard import demo_guard
app.middleware("http")(demo_guard)
app.include_router(audit.router)
app.mount("/static", StaticFiles(directory="app/static"), name="static")
app.include_router(auth_router.router)
app.include_router(deliveries.router)
app.include_router(production.router)
app.include_router(reports.router)
app.include_router(payments.router)
app.include_router(admin.router)
app.include_router(lookups.router)
app.include_router(customers.router)

@app.api_route("/health", methods=["GET", "HEAD"])
def health():
    return {"status": "ok"}

# Roles that may see the business snapshot on the home page
SNAPSHOT_ROLES = {"data_admin", "analyst", "plant_supervisor"}

AGING_SQL = """
    SELECT SUM(days_0_30)    AS b0,
           SUM(days_31_60)   AS b1,
           SUM(days_61_plus) AS b2
    FROM v_customer_balance_aging
"""


log = logging.getLogger("uvicorn.error")


def _safe_one(sql: str):
    """Run a snapshot query; a missing grant or wrong column hides that card instead of breaking Home."""
    try:
        return fetch_one(sql)
    except Exception as e:
        log.warning("Home snapshot query failed: %s | %s", e, " ".join(sql.split()))
        return None


@app.get("/")
def dashboard(request: Request, user: dict = Depends(current_user)):
    snap = None
    if SNAPSHOT_ROLES & set(user["roles"]):
        snap = {
            "caps": _safe_one("SELECT caps_remaining FROM v_cap_stock"),
            "flow": _safe_one("SELECT bottles_filled, bottles_delivered FROM v_filled_vs_delivered"),
            "aging": _safe_one(AGING_SQL),
            "customers": _safe_one("SELECT COUNT(*) FILTER (WHERE is_active) AS n FROM customer"),
            "deliveries": _safe_one("SELECT COUNT(*) AS n FROM delivery"),
            "collected": _safe_one("SELECT COALESCE(SUM(amount), 0) AS n FROM payment"),
        }
    return templates.TemplateResponse(request, "dashboard.html", {"user": user, "snap": snap})