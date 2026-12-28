<<<<<<< HEAD
from fastapi import APIRouter, Depends, Form, Request

from ..auth import require_role
from ..db import pool
from ..edit_utils import back_url, change, paged_numbered, region_customer_filter
from ..templating import templates

router = APIRouter(prefix="/customers", tags=["customers"])
entry = require_role("data_entry")


def _regions(conn):
    return conn.execute("SELECT region_id, name FROM region ORDER BY name").fetchall()


@router.get("/new")
def new_form(request: Request, user: dict = Depends(entry)):
    with pool.connection() as conn:
        regions = _regions(conn)
    return templates.TemplateResponse(request, "customers_new.html", {
        "user": user, "regions": regions, "done": request.query_params.get("done")})


@router.post("/new")
def add(name: str = Form(...), region_id: int = Form(...), standing_qty: int = Form(0),
        phone: str = Form(""), address: str = Form(""), user: dict = Depends(entry)):
    return change(user,
        "INSERT INTO customer (name, phone, address, region_id, standing_qty) "
        "VALUES (NULLIF(%s, ''), NULLIF(%s, ''), NULLIF(%s, ''), %s, %s)",
        (name.strip(), phone.strip(), address.strip(), region_id, standing_qty),
        "/customers/new", "/customers/new", "saved")


@router.get("/status")
def status_list(request: Request, user: dict = Depends(entry)):
    with pool.connection() as conn:
        region_id, customer_id, customers = region_customer_filter(request, conn)
        where, params = [], []
        if region_id:
            where.append("c.region_id = %s")
            params.append(region_id)
        if customer_id:
            where.append("c.customer_id = %s")
            params.append(customer_id)
        sql = ("SELECT c.customer_id, c.name, c.phone, c.is_active, r.name AS region "
               "FROM customer c JOIN region r ON r.region_id = c.region_id")
        if where:
            sql += " WHERE " + " AND ".join(where)
        rows, pg = paged_numbered(request, conn, sql + " ORDER BY c.name, c.customer_id", params)
        regions = _regions(conn)
    return templates.TemplateResponse(request, "customers_status.html", {
        "user": user, "rows": rows, "pg": pg, "regions": regions, "customers": customers,
        "region_id": region_id, "customer_id": customer_id, "back": back_url(request),
        "done": request.query_params.get("done")})


@router.post("/status")
def set_status(customer_id: int = Form(...), active: bool = Form(...),
               back: str = Form("/customers/status"), user: dict = Depends(entry)):
    return change(user, "UPDATE customer SET is_active = %s WHERE customer_id = %s",
=======
from fastapi import APIRouter, Depends, Form, Request

from ..auth import require_role
from ..db import pool
from ..edit_utils import back_url, change, paged_numbered, region_customer_filter
from ..templating import templates

router = APIRouter(prefix="/customers", tags=["customers"])
entry = require_role("data_entry")


def _regions(conn):
    return conn.execute("SELECT region_id, name FROM region ORDER BY name").fetchall()


@router.get("/new")
def new_form(request: Request, user: dict = Depends(entry)):
    with pool.connection() as conn:
        regions = _regions(conn)
    return templates.TemplateResponse(request, "customers_new.html", {
        "user": user, "regions": regions, "done": request.query_params.get("done")})


@router.post("/new")
def add(name: str = Form(...), region_id: int = Form(...), standing_qty: int = Form(0),
        phone: str = Form(""), address: str = Form(""), user: dict = Depends(entry)):
    return change(user,
        "INSERT INTO customer (name, phone, address, region_id, standing_qty) "
        "VALUES (NULLIF(%s, ''), NULLIF(%s, ''), NULLIF(%s, ''), %s, %s)",
        (name.strip(), phone.strip(), address.strip(), region_id, standing_qty),
        "/customers/new", "/customers/new", "saved")


@router.get("/status")
def status_list(request: Request, user: dict = Depends(entry)):
    with pool.connection() as conn:
        region_id, customer_id, customers = region_customer_filter(request, conn)
        where, params = [], []
        if region_id:
            where.append("c.region_id = %s")
            params.append(region_id)
        if customer_id:
            where.append("c.customer_id = %s")
            params.append(customer_id)
        sql = ("SELECT c.customer_id, c.name, c.phone, c.is_active, r.name AS region "
               "FROM customer c JOIN region r ON r.region_id = c.region_id")
        if where:
            sql += " WHERE " + " AND ".join(where)
        rows, pg = paged_numbered(request, conn, sql + " ORDER BY c.name, c.customer_id", params)
        regions = _regions(conn)
    return templates.TemplateResponse(request, "customers_status.html", {
        "user": user, "rows": rows, "pg": pg, "regions": regions, "customers": customers,
        "region_id": region_id, "customer_id": customer_id, "back": back_url(request),
        "done": request.query_params.get("done")})


@router.post("/status")
def set_status(customer_id: int = Form(...), active: bool = Form(...),
               back: str = Form("/customers/status"), user: dict = Depends(entry)):
    return change(user, "UPDATE customer SET is_active = %s WHERE customer_id = %s",
>>>>>>> 31cc8af (connecting database)
                  (active, customer_id), "/customers/status", back, "saved")