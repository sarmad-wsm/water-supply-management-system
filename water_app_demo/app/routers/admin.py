from fastapi import APIRouter, Depends, Request
from fastapi.templating import Jinja2Templates

from ..db import pool
from ..auth import require_role
from ..edit_utils import PAGE_SIZE, get_page, _url as page_url

router = APIRouter(prefix="/admin")
from ..templating import templates
admin_only = Depends(require_role("data_admin"))


# ---------- audit log viewer ----------
@router.get("/audit")
def audit_page(request: Request, user=admin_only):
    page = get_page(request)
    with pool.connection() as conn:
        rows = conn.execute("""
            SELECT a.changed_at, a.table_name, a.row_pk, a.action,
                   COALESCE(e.name, '(direct DB: ' || a.db_user || ')') AS who,
                   a.old_data, a.new_data
            FROM audit_log a LEFT JOIN employee e ON e.employee_id = a.changed_by
            ORDER BY a.audit_id DESC
            LIMIT %s OFFSET %s
        """, (PAGE_SIZE + 1, (page - 1) * PAGE_SIZE)).fetchall()
    has_next = len(rows) > PAGE_SIZE
    return templates.TemplateResponse(request, "admin_audit.html", {
        "user": user, "rows": rows[:PAGE_SIZE],
        "prev_url": page_url(request, page=page - 1) if page > 1 else None,
        "next_url": page_url(request, page=page + 1) if has_next else None})
