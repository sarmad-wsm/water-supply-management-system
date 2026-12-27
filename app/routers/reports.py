"""Read-only reports served straight from the Postgres analytics views.

All logic lives in the views; this module only runs SELECT * on a
whitelisted view and renders it (HTML table or CSV).
"""
import csv
import io
from datetime import date
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import HTMLResponse, StreamingResponse
from fastapi.templating import Jinja2Templates
from psycopg import sql

from ..auth import require_role
from ..db import pool

router = APIRouter(prefix="/reports", tags=["reports"])

ANALYST = ("analyst",)
PRODUCTION_ROLES = ("analyst", "plant_supervisor")
ALL_REPORT_ROLES = ("analyst", "plant_supervisor")
from ..templating import templates

# slug -> report definition. Only these views can ever be queried.
REPORTS = {
    "sales-monthly": {
        "title": "Sales by region (monthly)",
        "view": "v_sales_monthly_by_region",
        "order": ["month DESC", "region_name"],
        "group": "Sales",
    },
    "sales-daily": {
        "title": "Sales by region (daily)",
        "view": "v_sales_daily_by_region",
        "order": ["run_date DESC", "region_name"],
        "date_col": "run_date",       # enables ?start=&end= filtering
        "group": "Sales",
    },
    "customer-balance": {
        "title": "Customer balances",
        "view": "v_customer_balance",
        "order": ["outstanding_balance DESC"],
        "group": "Customers and receivables",
    },
    "balance-aging": {
        "title": "Receivables aging",
        "view": "v_customer_balance_aging",
        "order": ["total_outstanding DESC"],
        "group": "Customers and receivables",
    },
    "bottles-held": {
        "title": "Bottles held by customers",
        "view": "v_customer_bottles_held",
        "order": ["bottles_held DESC"],
        "group": "Customers and receivables",
    },
    "production-monthly": {
        "roles": PRODUCTION_ROLES,
        "title": "Production (monthly)",
        "view": "v_production_monthly",
        "order": ["month DESC"],
        "group": "Production and inventory",
    },
    "cap-stock": {
        "roles": PRODUCTION_ROLES,
        "title": "Cap stock",
        "view": "v_cap_stock",
        "order": [],
        "group": "Production and inventory",
    },
    "filled-vs-delivered": {
        "roles": PRODUCTION_ROLES,
        "title": "Bottles filled vs delivered",
        "view": "v_filled_vs_delivered",
        "order": [],
        "group": "Production and inventory",
    },
    "payments-monthly": {
        "title": "Payments by method (monthly)",
        "view": "v_payments_monthly_by_method",
        "order": ["month DESC", "method"],
        "group": "Payments",
    },
}


def _run_report(cfg: dict, start: date | None, end: date | None):
    query = sql.SQL("SELECT * FROM {}").format(sql.Identifier(cfg["view"]))
    params: list = []

    date_col = cfg.get("date_col")
    conditions = []
    if date_col and start:
        conditions.append(sql.SQL("{} >= %s").format(sql.Identifier(date_col)))
        params.append(start)
    if date_col and end:
        conditions.append(sql.SQL("{} <= %s").format(sql.Identifier(date_col)))
        params.append(end)
    if conditions:
        query += sql.SQL(" WHERE ") + sql.SQL(" AND ").join(conditions)

    if cfg["order"]:
        # order strings come from the REPORTS dict above, never from user input
        query += sql.SQL(" ORDER BY ") + sql.SQL(", ").join(sql.SQL(o) for o in cfg["order"])

    with pool.connection() as conn:
        cur = conn.execute(query, params)
        rows = cur.fetchall()                      # dict rows (pool uses dict_row)
        columns = [d.name for d in cur.description]
    return columns, rows


def _allowed(cfg: dict, user: dict) -> bool:
    if "data_admin" in user["roles"]:
        return True
    return bool(set(cfg.get("roles", ANALYST)) & set(user["roles"]))


@router.get("", response_class=HTMLResponse)
def reports_index(request: Request, user=Depends(require_role(*ALL_REPORT_ROLES))):
    groups: dict[str, list] = {}
    for slug, cfg in REPORTS.items():
        if not _allowed(cfg, user):
            continue
        groups.setdefault(cfg["group"], []).append({"slug": slug, "title": cfg["title"]})
    return templates.TemplateResponse(
        request, "reports_index.html", {"user": user, "groups": groups}
    )


@router.get("/{slug}", response_class=HTMLResponse)
def report_view(
    slug: str,
    request: Request,
    start: date | None = None,
    end: date | None = None,
    format: str = "html",
    user=Depends(require_role(*ALL_REPORT_ROLES)),
):
    cfg = REPORTS.get(slug)
    if cfg is None:
        raise HTTPException(status_code=404, detail="Unknown report")
    if not _allowed(cfg, user):
        raise HTTPException(status_code=403, detail="Not allowed for your role")

    columns, rows = _run_report(cfg, start, end)

    if format == "csv":
        buf = io.StringIO()
        writer = csv.writer(buf)
        writer.writerow(columns)
        for r in rows:
            writer.writerow([r[c] for c in columns])
        buf.seek(0)
        return StreamingResponse(
            iter([buf.getvalue()]),
            media_type="text/csv",
            headers={"Content-Disposition": f'attachment; filename="{slug}.csv"'},
        )

    return templates.TemplateResponse(
        request,
        "report.html",
        {
            "user": user,
            "slug": slug,
            "title": cfg["title"],
            "columns": columns,
            "rows": rows,
            "has_dates": "date_col" in cfg,
            "start": start,
            "end": end,
        },
    )