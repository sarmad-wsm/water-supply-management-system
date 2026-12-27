from fastapi import APIRouter, Form, Request
from fastapi.responses import RedirectResponse
from ..auth import authenticate, get_roles, create_token, COOKIE, TOKEN_HOURS
from ..config import settings
from ..templating import templates

router = APIRouter()

@router.get("/login")
def login_page(request: Request):
    return templates.TemplateResponse(request, "login.html", {"error": None})

@router.post("/login")
def login(request: Request, username: str = Form(...), password: str = Form(...)):
    emp = authenticate(username, password)
    if not emp:
        return templates.TemplateResponse(
            request, "login.html", {"error": "Invalid username or password"}, status_code=401
        )
    token = create_token(emp["employee_id"], emp["name"], get_roles(emp["employee_id"]))
    resp = RedirectResponse("/", status_code=303)
    resp.set_cookie(COOKIE, token, httponly=True, samesite="lax",
                    max_age=TOKEN_HOURS * 3600, secure=settings.demo_mode)
    return resp

@router.post("/logout")
def logout():
    resp = RedirectResponse("/login", status_code=303)
    resp.delete_cookie(COOKIE)
    return resp