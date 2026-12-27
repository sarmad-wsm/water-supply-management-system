from datetime import datetime
from decimal import Decimal, InvalidOperation
from pathlib import Path

import psycopg
from fastapi import APIRouter, Depends, Form, HTTPException, Request
from fastapi.responses import RedirectResponse
from fastapi.templating import Jinja2Templates

from .. import db
from ..auth import require_role, current_user
from ..edit_utils import ADMIN_ROLE, back_url, change, is_active_customer, paged_numbered, region_customer_filter

router = APIRouter(prefix="/payments", tags=["payments"])
from ..templating import templates


def get_methods() -> list[str]:
    """Read the labels of the enum type used by payment.method, so nothing is hardcoded."""
    rows = db.fetch_all(
        """
        SELECT e.enumlabel
        FROM pg_enum e
        WHERE e.enumtypid = (
            SELECT atttypid FROM pg_attribute
            WHERE attrelid = 'payment'::regclass AND attname = 'method'
        )
        ORDER BY e.enumsortorder
        """
    )
    return [r["enumlabel"] for r in rows]


def parse_amount(raw: str) -> Decimal:
    try:
        amount = Decimal(raw)
    except InvalidOperation:
        raise HTTPException(status_code=400, detail="Amount must be a number")
    if amount <= 0:
        raise HTTPException(status_code=400, detail="Amount must be greater than zero")
    return amount


def record_payment(conn, customer_id: int, amount: Decimal, method: str, entered_by: int) -> int:
    """Insert one payment row on the given connection and return its payment_id.

    Takes a connection (not the pool) so the delivery page can call it inside the
    same transaction as its delivery insert: both rows are saved, or neither.
    """
    row = conn.execute(
        """
        INSERT INTO payment (customer_id, amount, method, entered_by)
        VALUES (%s, %s, %s, %s)
        RETURNING payment_id
        """,
        (customer_id, amount, method, entered_by),
    ).fetchone()
    return row["payment_id"]


@router.get("")
def payments_page(request: Request, user: dict = Depends(current_user)):
    method_filter = request.query_params.get("method", "")

    with db.pool.connection() as conn:
        region_id, customer_id, filter_customers = region_customer_filter(request, conn)

        where, params = [], []
        if region_id:
            where.append("c.region_id = %s")
            params.append(region_id)
        if customer_id:
            where.append("p.customer_id = %s")
            params.append(customer_id)
        if method_filter:
            where.append("p.method::text = %s")
            params.append(method_filter)
        where_sql = ("WHERE " + " AND ".join(where)) if where else ""

        sql = f"""
            SELECT p.payment_id, p.paid_at, p.customer_id, c.name AS customer,
                   p.amount, p.method, e.name AS entered_by
            FROM payment p
            JOIN customer c ON c.customer_id = p.customer_id
            LEFT JOIN employee e ON e.employee_id = p.entered_by
            {where_sql}
            ORDER BY p.paid_at DESC, p.payment_id DESC
        """
        rows, pg = paged_numbered(request, conn, sql, tuple(params))
        regions = conn.execute("SELECT region_id, name FROM region ORDER BY name").fetchall()
        customers = conn.execute("SELECT customer_id, name, is_active FROM customer ORDER BY name").fetchall()

    roles = set(user["roles"])
    return templates.TemplateResponse(request, "payments.html", {
        "user": user,
        "payments": rows,
        "pg": pg,
        "customers": customers,            # record-payment form + row editing (templates keep active ones)
        "filter_customers": filter_customers,  # filtered list: filter dropdown only
        "regions": regions,
        "region_filter": region_id,
        "customer_filter": customer_id,
        "methods": get_methods(),
        "method_filter": method_filter,
        "can_enter": bool(roles & {"data_entry", ADMIN_ROLE}),
        "done": request.query_params.get("done"),
        "back": back_url(request),
    })

@router.post("")
def add_payment(
    customer_id: int = Form(...),
    amount: str = Form(...),
    method: str = Form(...),
    user: dict = Depends(require_role("data_entry")),
):
    if method not in get_methods():
        raise HTTPException(status_code=400, detail="Unknown payment method")
    amount_val = parse_amount(amount)
    with db.pool.connection() as conn:
        if not is_active_customer(conn, customer_id):
            raise HTTPException(status_code=400, detail="Customer is inactive")
        record_payment(conn, customer_id, amount_val, method, user["id"])
    return RedirectResponse("/payments", status_code=303)

@router.post("/{payment_id}/update")
def update_payment(payment_id: int, paid_at: datetime = Form(...),
                   customer_id: int = Form(...), amount: str = Form(...), method: str = Form(...),
                   back: str = Form(""), user: dict = Depends(require_role(ADMIN_ROLE))):
    if method not in get_methods():
        raise HTTPException(status_code=400, detail="Unknown payment method")
    amount_val = parse_amount(amount)

    def apply(conn):
        old = conn.execute("SELECT customer_id FROM payment WHERE payment_id = %s",
                           (payment_id,)).fetchone()
        # A row may keep its current customer, but can only move to an active one.
        if old and customer_id != old["customer_id"] and not is_active_customer(conn, customer_id):
            raise psycopg.DataError("inactive customer")
        conn.execute("UPDATE payment SET paid_at = %s, customer_id = %s, amount = %s, method = %s "
                     "WHERE payment_id = %s",
                     (paid_at, customer_id, amount_val, method, payment_id))

    return change(user, apply, None, "/payments", back, "saved")


@router.post("/{payment_id}/delete")
def delete_payment(payment_id: int, back: str = Form(""),
                   user: dict = Depends(require_role(ADMIN_ROLE))):
    return change(user, "DELETE FROM payment WHERE payment_id = %s", (payment_id,),
                  "/payments", back, "deleted")