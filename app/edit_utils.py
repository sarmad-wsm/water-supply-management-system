<<<<<<< HEAD
from urllib.parse import urlencode
from math import ceil


import psycopg
from fastapi.responses import RedirectResponse

from .db import pool

PAGE_SIZE = 20
ADMIN_ROLE = "data_admin"


def get_page(request, key="page") -> int:
    try:
        return max(int(request.query_params.get(key, 1)), 1)
    except ValueError:
        return 1

def int_param(request, key):
    v = request.query_params.get(key, "")
    return int(v) if v.isdecimal() else None


def customers_in_region(conn, region_id=None):
    if region_id:
        return conn.execute(
            "SELECT customer_id, name FROM customer WHERE region_id = %s ORDER BY name",
            (region_id,)).fetchall()
    return conn.execute("SELECT customer_id, name FROM customer ORDER BY name").fetchall()


def region_customer_filter(request, conn, region_key="filter_region", customer_key="customer"):
    """Read the region/customer filters; return (region_id, customer_id, customers_for_dropdown).

    The customer is dropped if it doesn't belong to the chosen region.
    """
    region_id = int_param(request, region_key)
    customer_id = int_param(request, customer_key)
    customers = customers_in_region(conn, region_id)
    if customer_id not in {c["customer_id"] for c in customers}:
        customer_id = None
    return region_id, customer_id, customers


def _url(request, **changes) -> str:
    params = [(k, v) for k, v in request.query_params.multi_items()
              if k != "done" and k not in changes]
    params += [(k, v) for k, v in changes.items() if v is not None]
    return request.url.path + ("?" + urlencode(params) if params else "")


def paged_numbered(request, conn, sql, params=(), key="page", window=2):
    """The one pagination function: run a list query (without LIMIT), return (rows, pg).

    pg holds page, pages, total, first, last, prev_url, next_url and the numbered items.
    Filters in the query string are kept in every page link.
    """
    total = conn.execute(f"SELECT COUNT(*) AS n FROM ({sql}) AS t", params).fetchone()["n"]
    pages = max(1, ceil(total / PAGE_SIZE))
    page = min(get_page(request, key), pages)
    rows = conn.execute(sql + " LIMIT %s OFFSET %s",
                        (*params, PAGE_SIZE, (page - 1) * PAGE_SIZE)).fetchall()

    items, last = [], 0
    for n in range(1, pages + 1):
        if n == 1 or n == pages or abs(n - page) <= window:
            if last and n - last > 1:
                items.append(None)  # gap, shown as an ellipsis
            items.append({"n": n, "url": _url(request, **{key: n}), "current": n == page})
            last = n

    pg = {
        "page": page, "pages": pages, "total": total,
        "first": (page - 1) * PAGE_SIZE + 1 if total else 0,
        "last": min(page * PAGE_SIZE, total),
        "prev_url": _url(request, **{key: page - 1}) if page > 1 else None,
        "next_url": _url(request, **{key: page + 1}) if page < pages else None,
        "items": items,
    }
    return rows, pg


def paged(request, conn, sql, params=(), key="page"):
    """Prev/Next shortcut over paged_numbered(), so every page shares one implementation.

    Returns (rows, prev_url, next_url). Pages that want page numbers should call
    paged_numbered() directly and pass pg to the pager macro.
    """
    rows, pg = paged_numbered(request, conn, sql, params, key)
    return rows, pg["prev_url"], pg["next_url"]


def back_url(request) -> str:
    return _url(request)


def change(user, sql, params, path, back, flag, check_caps=False):
    """Run one UPDATE/DELETE, tag it for the audit trigger, redirect to the list."""
    try:
        with pool.connection() as conn:
            conn.execute("SELECT set_config('app.current_employee', %s, true)",
                         (str(user["id"]),))
            if callable(sql):
                sql(conn)
            else:
                conn.execute(sql, params)
            if check_caps and conn.execute(
                    "SELECT caps_remaining FROM v_cap_stock").fetchone()["caps_remaining"] < 0:
                conn.rollback()
                flag = "stock"
    except (psycopg.IntegrityError, psycopg.DataError):
        flag = "failed"
    if back != path and not back.startswith(path + "?"):
        back = path
    sep = "&" if "?" in back else "?"
    return RedirectResponse(f"{back}{sep}done={flag}", status_code=303)
    

def is_active_customer(conn, customer_id) -> bool:
    return conn.execute("SELECT 1 FROM customer WHERE customer_id = %s AND is_active",
=======
from urllib.parse import urlencode
from math import ceil


import psycopg
from fastapi.responses import RedirectResponse

from .db import pool

PAGE_SIZE = 20
ADMIN_ROLE = "data_admin"


def get_page(request, key="page") -> int:
    try:
        return max(int(request.query_params.get(key, 1)), 1)
    except ValueError:
        return 1

def int_param(request, key):
    v = request.query_params.get(key, "")
    return int(v) if v.isdecimal() else None


def customers_in_region(conn, region_id=None):
    if region_id:
        return conn.execute(
            "SELECT customer_id, name FROM customer WHERE region_id = %s ORDER BY name",
            (region_id,)).fetchall()
    return conn.execute("SELECT customer_id, name FROM customer ORDER BY name").fetchall()


def region_customer_filter(request, conn, region_key="filter_region", customer_key="customer"):
    """Read the region/customer filters; return (region_id, customer_id, customers_for_dropdown).

    The customer is dropped if it doesn't belong to the chosen region.
    """
    region_id = int_param(request, region_key)
    customer_id = int_param(request, customer_key)
    customers = customers_in_region(conn, region_id)
    if customer_id not in {c["customer_id"] for c in customers}:
        customer_id = None
    return region_id, customer_id, customers


def _url(request, **changes) -> str:
    params = [(k, v) for k, v in request.query_params.multi_items()
              if k != "done" and k not in changes]
    params += [(k, v) for k, v in changes.items() if v is not None]
    return request.url.path + ("?" + urlencode(params) if params else "")


def paged_numbered(request, conn, sql, params=(), key="page", window=2):
    """The one pagination function: run a list query (without LIMIT), return (rows, pg).

    pg holds page, pages, total, first, last, prev_url, next_url and the numbered items.
    Filters in the query string are kept in every page link.
    """
    total = conn.execute(f"SELECT COUNT(*) AS n FROM ({sql}) AS t", params).fetchone()["n"]
    pages = max(1, ceil(total / PAGE_SIZE))
    page = min(get_page(request, key), pages)
    rows = conn.execute(sql + " LIMIT %s OFFSET %s",
                        (*params, PAGE_SIZE, (page - 1) * PAGE_SIZE)).fetchall()

    items, last = [], 0
    for n in range(1, pages + 1):
        if n == 1 or n == pages or abs(n - page) <= window:
            if last and n - last > 1:
                items.append(None)  # gap, shown as an ellipsis
            items.append({"n": n, "url": _url(request, **{key: n}), "current": n == page})
            last = n

    pg = {
        "page": page, "pages": pages, "total": total,
        "first": (page - 1) * PAGE_SIZE + 1 if total else 0,
        "last": min(page * PAGE_SIZE, total),
        "prev_url": _url(request, **{key: page - 1}) if page > 1 else None,
        "next_url": _url(request, **{key: page + 1}) if page < pages else None,
        "items": items,
    }
    return rows, pg


def paged(request, conn, sql, params=(), key="page"):
    """Prev/Next shortcut over paged_numbered(), so every page shares one implementation.

    Returns (rows, prev_url, next_url). Pages that want page numbers should call
    paged_numbered() directly and pass pg to the pager macro.
    """
    rows, pg = paged_numbered(request, conn, sql, params, key)
    return rows, pg["prev_url"], pg["next_url"]


def back_url(request) -> str:
    return _url(request)


def change(user, sql, params, path, back, flag, check_caps=False):
    """Run one UPDATE/DELETE, tag it for the audit trigger, redirect to the list."""
    try:
        with pool.connection() as conn:
            conn.execute("SELECT set_config('app.current_employee', %s, true)",
                         (str(user["id"]),))
            if callable(sql):
                sql(conn)
            else:
                conn.execute(sql, params)
            if check_caps and conn.execute(
                    "SELECT caps_remaining FROM v_cap_stock").fetchone()["caps_remaining"] < 0:
                conn.rollback()
                flag = "stock"
    except (psycopg.IntegrityError, psycopg.DataError):
        flag = "failed"
    if back != path and not back.startswith(path + "?"):
        back = path
    sep = "&" if "?" in back else "?"
    return RedirectResponse(f"{back}{sep}done={flag}", status_code=303)
    

def is_active_customer(conn, customer_id) -> bool:
    return conn.execute("SELECT 1 FROM customer WHERE customer_id = %s AND is_active",
>>>>>>> 31cc8af (connecting database)
                        (customer_id,)).fetchone() is not None