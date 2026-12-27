from datetime import date
from decimal import Decimal
import psycopg
from fastapi import APIRouter, Depends, Form, Query, Request
from fastapi.responses import RedirectResponse
from fastapi.templating import Jinja2Templates

from ..db import pool
from ..auth import require_role
from ..edit_utils import ADMIN_ROLE, back_url, change, is_active_customer, paged_numbered, region_customer_filter

router = APIRouter()
from ..templating import templates
METHODS = ["cash","online"]


def load_setup_data(conn):
    regions = conn.execute("SELECT region_id, name FROM region ORDER BY name").fetchall()
    drivers = conn.execute("""
        SELECT e.employee_id, e.name
        FROM employee e
        JOIN employee_role er ON er.employee_id = e.employee_id
        JOIN role r ON r.role_id = er.role_id
        WHERE r.role_name = 'driver'
        ORDER BY e.name
    """).fetchall()
    return regions, drivers


def load_grid(conn, run_date, region_ids):
    rows = conn.execute("""
        SELECT DISTINCT ON (region_id) region_id, price_per_bottle
        FROM region_price
        WHERE region_id = ANY(%s) AND effective_from <= %s
        ORDER BY region_id, effective_from DESC
    """, (region_ids, run_date)).fetchall()
    prices = {r["region_id"]: r["price_per_bottle"] for r in rows}

    customers = conn.execute("""
        SELECT c.customer_id, c.name, c.region_id, c.standing_qty, r.name AS region_name
        FROM customer c JOIN region r ON r.region_id = c.region_id
        WHERE c.is_active AND c.region_id = ANY(%s)
        ORDER BY r.name, c.name
    """, (region_ids,)).fetchall()
    for c in customers:
        c["price"] = prices.get(c["region_id"])
    return customers, prices


def parse_date(value):
    try:
        return date.fromisoformat(value) if value else None
    except ValueError:
        return None


def delivery_list(request, conn):
    region, customer, filter_customers = region_customer_filter(request, conn)
    d_from = request.query_params.get("date_from", "")
    d_to = request.query_params.get("date_to", "")
    where, params = [], []
    if customer:
        where.append("d.customer_id = %s"); params.append(customer)
    if region:
        where.append("c.region_id = %s"); params.append(region)
    if parse_date(d_from):
        where.append("sr.run_date >= %s"); params.append(parse_date(d_from))
    if parse_date(d_to):
        where.append("sr.run_date <= %s"); params.append(parse_date(d_to))
    clause = ("WHERE " + " AND ".join(where)) if where else ""
    rows, pg = paged_numbered(request, conn, f"""
        SELECT d.delivery_id, sr.run_date, d.customer_id, c.name AS customer,
               d.delivered_qty, d.empties_returned, d.unit_price
        FROM delivery d
        JOIN supply_run sr ON sr.run_id = d.run_id
        JOIN customer c ON c.customer_id = d.customer_id
        {clause}
        ORDER BY sr.run_date DESC, d.delivery_id DESC
    """, params)
    return {"deliveries": rows, "pg": pg,
            "all_customers": conn.execute("SELECT customer_id, name, is_active FROM customer ORDER BY name").fetchall(),"filter_customers": filter_customers,
            "customer_filter": customer, "region_filter": region,
            "date_from": d_from, "date_to": d_to,
            "back": back_url(request), "done": request.query_params.get("done"),
            # kept so the current logged_deliveries.html keeps working unchanged
            "prev_url": pg["prev_url"], "next_url": pg["next_url"],
            "page": pg["page"], "pages": pg["pages"], "links": pg["items"]}


@router.get("/delivery-entry")
def entry_page(request: Request, run_date: date | None = None,
               driver_id: int | None = None,
               region_id: list[int] = Query(default=[]),
               user=Depends(require_role("data_entry"))):
    error = "No price is set for a selected region on that date." \
        if request.query_params.get("error") == "price" else None
    customers = []
    with pool.connection() as conn:
        regions, drivers = load_setup_data(conn)
        if run_date and driver_id and region_id:
            customers, prices = load_grid(conn, run_date, region_id)
            if any(r not in prices for r in region_id):
                error = "No price is set for a selected region on that date."
                customers = []
    return templates.TemplateResponse(request, "delivery_entry.html", {
    "user": user, "regions": regions, "drivers": drivers,
    "customers": customers, "methods": METHODS, "error": error,
    "saved": request.query_params.get("saved") == "1",
    "run_date": run_date or date.today(), "driver_id": driver_id,
    "selected_regions": region_id,
})


@router.get("/delivery-entry/logged")
def logged_page(request: Request, user=Depends(require_role(ADMIN_ROLE))):
    with pool.connection() as conn:
        regions, _ = load_setup_data(conn)
        context = delivery_list(request, conn)
    return templates.TemplateResponse(request, "logged_deliveries.html",
                                      {"user": user, "regions": regions, **context})


@router.post("/delivery-entry")
async def save_entry(request: Request, user=Depends(require_role("data_entry"))):
    form = await request.form()
    run_date = date.fromisoformat(form["run_date"])
    driver_id = int(form["driver_id"])
    region_ids = [int(x) for x in form.getlist("region_id")]
    emp_id = user["id"]

    with pool.connection() as conn:
        customers, prices = load_grid(conn, run_date, region_ids)
        if any(r not in prices for r in region_ids):
            return RedirectResponse("/delivery-entry?error=price", status_code=303)

        run_id = conn.execute(
            "INSERT INTO supply_run (run_date, driver_id) VALUES (%s, %s) RETURNING run_id",
            (run_date, driver_id)).fetchone()["run_id"]
        for rid in region_ids:
            conn.execute("INSERT INTO supply_run_region (run_id, region_id) VALUES (%s, %s)",
                         (run_id, rid))

        # Only customers in the selected regions are read from the form,
        # so a tampered form can't add a customer from another region.
        for c in customers:
            cid = c["customer_id"]
            qty = (form.get(f"qty_{cid}") or "").strip()
            if qty == "":
                continue                        # blank = not served
            empties = int(form.get(f"empties_{cid}") or 0)
            conn.execute("""
                INSERT INTO delivery (run_id, customer_id, delivered_qty,
                                      empties_returned, unit_price, entered_by)
                VALUES (%s, %s, %s, %s, %s, %s)
            """, (run_id, cid, int(qty), empties, c["price"], emp_id))

            pay = (form.get(f"pay_{cid}") or "").strip()
            if pay and float(pay) > 0:
                method = form.get(f"method_{cid}", "cash")
                if method not in METHODS:
                    method = "cash"
                conn.execute("""
                    INSERT INTO payment (customer_id, amount, method, entered_by)
                    VALUES (%s, %s, %s, %s)
                """, (cid, pay, method, emp_id))

    return RedirectResponse("/delivery-entry?saved=1", status_code=303)

@router.post("/delivery-entry/{delivery_id}/update")
def update_delivery(delivery_id: int, run_date: date = Form(...),
                    customer_id: int = Form(...), delivered_qty: int = Form(..., ge=0),
                    empties_returned: int = Form(..., ge=0),
                    unit_price: Decimal = Form(..., ge=0), back: str = Form(""),
                    user=Depends(require_role(ADMIN_ROLE))):
    def apply(conn):
        old = conn.execute("""
            SELECT d.run_id, d.customer_id, sr.run_date, sr.driver_id
            FROM delivery d JOIN supply_run sr ON sr.run_id = d.run_id
            WHERE d.delivery_id = %s""", (delivery_id,)).fetchone()
        if not old:
            return
        if customer_id != old["customer_id"] and not is_active_customer(conn, customer_id):
            raise psycopg.DataError("inactive customer")
        run_id = old["run_id"]
        # The date belongs to the whole supply run, so move only this delivery
        # to a run on the new date (same driver), creating one if needed.
        if run_date != old["run_date"]:
            run = conn.execute(
                "SELECT run_id FROM supply_run WHERE run_date = %s AND driver_id = %s "
                "ORDER BY run_id LIMIT 1", (run_date, old["driver_id"])).fetchone()
            if not run:
                run = conn.execute(
                    "INSERT INTO supply_run (run_date, driver_id) VALUES (%s, %s) RETURNING run_id",
                    (run_date, old["driver_id"])).fetchone()
            run_id = run["run_id"]
        conn.execute("""
            INSERT INTO supply_run_region (run_id, region_id)
            SELECT %s, c.region_id FROM customer c
            WHERE c.customer_id = %s AND NOT EXISTS (
                SELECT 1 FROM supply_run_region x
                WHERE x.run_id = %s AND x.region_id = c.region_id)
        """, (run_id, customer_id, run_id))
        conn.execute("""
            UPDATE delivery SET run_id = %s, customer_id = %s, delivered_qty = %s,
                   empties_returned = %s, unit_price = %s
            WHERE delivery_id = %s
        """, (run_id, customer_id, delivered_qty, empties_returned, unit_price, delivery_id))

    return change(user, apply, None, "/delivery-entry/logged", back, "saved")


@router.post("/delivery-entry/{delivery_id}/delete")
def delete_delivery(delivery_id: int, back: str = Form(""),
                    user=Depends(require_role(ADMIN_ROLE))):
    return change(user, "DELETE FROM delivery WHERE delivery_id = %s", (delivery_id,),
                  "/delivery-entry/logged", back, "deleted")