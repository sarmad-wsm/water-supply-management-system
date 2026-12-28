<<<<<<< HEAD
from datetime import datetime, timedelta, timezone
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import Depends, HTTPException, Request
from .config import settings
from .db import fetch_one, fetch_all

ph = PasswordHasher()
ALGO = "HS256"
COOKIE = "access_token"
TOKEN_HOURS = 8

def authenticate(username: str, password: str):
    emp = fetch_one(
        "SELECT employee_id, name, password_hash FROM employee WHERE username = %s",
        (username,),
    )
    if not emp or not emp["password_hash"]:
        return None
    try:
        ph.verify(emp["password_hash"], password)
    except VerifyMismatchError:
        return None
    return emp

def get_roles(employee_id: int) -> list[str]:
    rows = fetch_all(
        """SELECT r.role_name FROM employee_role er
           JOIN role r ON r.role_id = er.role_id
           WHERE er.employee_id = %s""",
        (employee_id,),
    )
    return [r["role_name"] for r in rows]

def create_token(employee_id: int, name: str, roles: list[str]) -> str:
    payload = {
        "sub": str(employee_id),
        "name": name,
        "roles": roles,
        "exp": datetime.now(timezone.utc) + timedelta(hours=TOKEN_HOURS),
    }
    return jwt.encode(payload, settings.secret_key, algorithm=ALGO)

def _to_login():
    return HTTPException(status_code=303, headers={"Location": "/login"})

def current_user(request: Request) -> dict:
    token = request.cookies.get(COOKIE)
    if not token:
        raise _to_login()
    try:
        data = jwt.decode(token, settings.secret_key, algorithms=[ALGO])
    except jwt.PyJWTError:
        raise _to_login()
    return {"id": int(data["sub"]), "name": data["name"], "roles": data["roles"]}

ADMIN_ROLE = "data_admin"

def require_role(*allowed: str):
    def checker(user: dict = Depends(current_user)) -> dict:
        roles = set(user["roles"])
        if ADMIN_ROLE in roles or roles & set(allowed):
            return user
        raise HTTPException(status_code=403, detail="Not allowed for your role")
=======
from datetime import datetime, timedelta, timezone
import jwt
from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import Depends, HTTPException, Request
from .config import settings
from .db import fetch_one, fetch_all

ph = PasswordHasher()
ALGO = "HS256"
COOKIE = "access_token"
TOKEN_HOURS = 8

def authenticate(username: str, password: str):
    emp = fetch_one(
        "SELECT employee_id, name, password_hash FROM employee WHERE username = %s",
        (username,),
    )
    if not emp or not emp["password_hash"]:
        return None
    try:
        ph.verify(emp["password_hash"], password)
    except VerifyMismatchError:
        return None
    return emp

def get_roles(employee_id: int) -> list[str]:
    rows = fetch_all(
        """SELECT r.role_name FROM employee_role er
           JOIN role r ON r.role_id = er.role_id
           WHERE er.employee_id = %s""",
        (employee_id,),
    )
    return [r["role_name"] for r in rows]

def create_token(employee_id: int, name: str, roles: list[str]) -> str:
    payload = {
        "sub": str(employee_id),
        "name": name,
        "roles": roles,
        "exp": datetime.now(timezone.utc) + timedelta(hours=TOKEN_HOURS),
    }
    return jwt.encode(payload, settings.secret_key, algorithm=ALGO)

def _to_login():
    return HTTPException(status_code=303, headers={"Location": "/login"})

def current_user(request: Request) -> dict:
    token = request.cookies.get(COOKIE)
    if not token:
        raise _to_login()
    try:
        data = jwt.decode(token, settings.secret_key, algorithms=[ALGO])
    except jwt.PyJWTError:
        raise _to_login()
    return {"id": int(data["sub"]), "name": data["name"], "roles": data["roles"]}

ADMIN_ROLE = "data_admin"

def require_role(*allowed: str):
    def checker(user: dict = Depends(current_user)) -> dict:
        roles = set(user["roles"])
        if ADMIN_ROLE in roles or roles & set(allowed):
            return user
        raise HTTPException(status_code=403, detail="Not allowed for your role")
>>>>>>> 31cc8af (connecting database)
    return checker