from datetime import date
from decimal import Decimal
from fastapi import APIRouter, Depends, Form, Request
from fastapi.responses import RedirectResponse
from fastapi.templating import Jinja2Templates

from ..db import pool, fetch_all, fetch_one
from ..auth import require_role
from ..edit_utils import ADMIN_ROLE, back_url, change, paged_numbered

router = APIRouter()
from ..templating import templates

MESSAGES = {"batch_ok": "Production batch saved.", "caps_ok": "Cap purchase saved."}
ERRORS = {
    "caps_exceed": "That batch uses more caps than are in stock.",
    "invalid": "Check the values entered.",
}


@router.get("/production")
def production_page(request: Request, user=Depends(require_role("plant_supervisor"))):
    stock = fetch_one("SELECT caps_purchased, caps_used, caps_remaining FROM v_cap_stock")
    vendors = fetch_all("SELECT vendor_id, name FROM vendor ORDER BY name")
    with pool.connection() as conn:
        batches, b_pg = paged_numbered(request, conn, """
            SELECT batch_id, batch_date, bottles_filled, caps_used
            FROM production_batch ORDER BY batch_date DESC, batch_id DESC
        """, key="bpage")
        purchases, c_pg = paged_numbered(request, conn, """
            SELECT p.purchase_id, p.purchase_date, p.vendor_id, v.name AS vendor,
                   p.qty, p.unit_cost
            FROM cap_purchase p JOIN vendor v ON v.vendor_id = p.vendor_id
            ORDER BY p.purchase_date DESC, p.purchase_id DESC
        """, key="cpage")
    q = request.query_params
    return templates.TemplateResponse(request, "production.html", {
        "user": user, "stock": stock, "vendors": vendors,
        "batches": batches, "purchases": purchases, "today": date.today(),
        "b_pg": b_pg, "c_pg": c_pg,
        # kept so the current production.html keeps working unchanged
        "b_prev": b_pg["prev_url"], "b_next": b_pg["next_url"],
        "c_prev": c_pg["prev_url"], "c_next": c_pg["next_url"],
        "back": back_url(request), "done": q.get("done"),
        "msg": MESSAGES.get(q.get("msg")), "err": ERRORS.get(q.get("err")),
    })


@router.post("/production/batch")
def add_batch(batch_date: date = Form(...), bottles_filled: int = Form(...),
              caps_used: int = Form(...),
              user=Depends(require_role("plant_supervisor"))):
    if bottles_filled <= 0 or caps_used < 0:
        return RedirectResponse("/production?err=invalid", status_code=303)
    with pool.connection() as conn:
        remaining = conn.execute("SELECT caps_remaining FROM v_cap_stock").fetchone()["caps_remaining"]
        if caps_used > remaining:
            return RedirectResponse("/production?err=caps_exceed", status_code=303)
        conn.execute("""
            INSERT INTO production_batch (batch_date, bottles_filled, caps_used, entered_by)
            VALUES (%s, %s, %s, %s)
        """, (batch_date, bottles_filled, caps_used, user["id"]))
    return RedirectResponse("/production?msg=batch_ok", status_code=303)


@router.post("/production/caps")
def add_cap_purchase(vendor_id: int = Form(...), purchase_date: date = Form(...),
                     qty: int = Form(...), unit_cost: Decimal = Form(...),
                     user=Depends(require_role("plant_supervisor"))):
    if qty <= 0 or unit_cost < 0:
        return RedirectResponse("/production?err=invalid", status_code=303)
    with pool.connection() as conn:
        conn.execute("""
            INSERT INTO cap_purchase (vendor_id, purchase_date, qty, unit_cost)
            VALUES (%s, %s, %s, %s)
        """, (vendor_id, purchase_date, qty, unit_cost))
    return RedirectResponse("/production?msg=caps_ok", status_code=303)

@router.post("/production/batch/{batch_id}/update")
def update_batch(batch_id: int, batch_date: date = Form(...),
                 bottles_filled: int = Form(..., ge=1), caps_used: int = Form(..., ge=0),
                 back: str = Form(""), user=Depends(require_role(ADMIN_ROLE))):
    return change(user, """UPDATE production_batch SET batch_date = %s, bottles_filled = %s,
                  caps_used = %s WHERE batch_id = %s""",
                  (batch_date, bottles_filled, caps_used, batch_id),
                  "/production", back, "saved", check_caps=True)


@router.post("/production/batch/{batch_id}/delete")
def delete_batch(batch_id: int, back: str = Form(""),
                 user=Depends(require_role(ADMIN_ROLE))):
    return change(user, "DELETE FROM production_batch WHERE batch_id = %s", (batch_id,),
                  "/production", back, "deleted", check_caps=True)


@router.post("/production/caps/{purchase_id}/update")
def update_purchase(purchase_id: int, vendor_id: int = Form(...),
                    purchase_date: date = Form(...), qty: int = Form(..., ge=1),
                    unit_cost: Decimal = Form(..., ge=0), back: str = Form(""),
                    user=Depends(require_role(ADMIN_ROLE))):
    return change(user, """UPDATE cap_purchase SET vendor_id = %s, purchase_date = %s,
                  qty = %s, unit_cost = %s WHERE purchase_id = %s""",
                  (vendor_id, purchase_date, qty, unit_cost, purchase_id),
                  "/production", back, "saved", check_caps=True)


@router.post("/production/caps/{purchase_id}/delete")
def delete_purchase(purchase_id: int, back: str = Form(""),
                    user=Depends(require_role(ADMIN_ROLE))):
    return change(user, "DELETE FROM cap_purchase WHERE purchase_id = %s", (purchase_id,),
                  "/production", back, "deleted", check_caps=True)