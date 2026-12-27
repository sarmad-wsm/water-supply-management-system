from datetime import date

from fastapi import APIRouter, Depends, Request
from fastapi.templating import Jinja2Templates

from ..auth import require_role
from ..db import pool
from ..edit_utils import ADMIN_ROLE, int_param, paged_numbered

router = APIRouter(prefix="/audit", tags=["audit"])
from ..templating import templates

ACTIONS = ["INSERT", "UPDATE", "DELETE"]


def parse_date(value):
    try:
        return date.fromisoformat(value) if value else None
    except ValueError:
        return None


def build_changes(row):
    """List of {field, old, new} for the expandable detail of one log row."""
    old, new = row["old_data"] or {}, row["new_data"] or {}
    if row["action"] == "UPDATE":
        keys = [k for k in new if old.get(k) != new.get(k)]
    else:
        keys = list((new or old).keys())
    return [{"field": k, "old": old.get(k), "new": new.get(k)} for k in keys]


@router.get("")
def audit_page(request: Request, user: dict = Depends(require_role(ADMIN_ROLE))):
    q = request.query_params
    table = q.get("table", "")
    action = q.get("action", "")
    employee = int_param(request, "employee")
    d_from, d_to = q.get("date_from", ""), q.get("date_to", "")

    where, params = [], []
    if table:
        where.append("a.table_name = %s"); params.append(table)
    if action in ACTIONS:
        where.append("a.action = %s"); params.append(action)
    if employee:
        where.append("a.changed_by = %s"); params.append(employee)
    if parse_date(d_from):
        where.append("a.changed_at::date >= %s"); params.append(parse_date(d_from))
    if parse_date(d_to):
        where.append("a.changed_at::date <= %s"); params.append(parse_date(d_to))
    clause = ("WHERE " + " AND ".join(where)) if where else ""

    with pool.connection() as conn:
        rows, pg = paged_numbered(request, conn, f"""
            SELECT a.audit_id, a.changed_at, a.table_name, a.record_id, a.action,
                   a.old_data, a.new_data, e.name AS employee
            FROM audit_log a
            LEFT JOIN employee e ON e.employee_id = a.changed_by
            {clause}
            ORDER BY a.changed_at DESC, a.audit_id DESC
        """, tuple(params))
        tables = [r["table_name"] for r in conn.execute(
            "SELECT DISTINCT table_name FROM audit_log ORDER BY table_name").fetchall()]
        employees = conn.execute("""
            SELECT DISTINCT e.employee_id, e.name
            FROM employee e JOIN audit_log a ON a.changed_by = e.employee_id
            ORDER BY e.name""").fetchall()

    for r in rows:
        r["changes"] = build_changes(r)

    return templates.TemplateResponse(request, "audit.html", {
        "user": user, "rows": rows, "pg": pg,
        "tables": tables, "actions": ACTIONS, "employees": employees,
        "table_filter": table, "action_filter": action, "employee_filter": employee,
        "date_from": d_from, "date_to": d_to,
    })