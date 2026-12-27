import time
from collections import defaultdict, deque
from fastapi.responses import PlainTextResponse
from .config import settings

_hits = defaultdict(deque)

def _too_many(key, limit, window=60):
    now, q = time.monotonic(), _hits[key]
    while q and now - q[0] > window:
        q.popleft()
    if len(q) >= limit:
        return True
    q.append(now)
    return False

async def demo_guard(request, call_next):
    if settings.demo_mode and request.method == "POST":
        path = request.url.path.rstrip("/")
        if path.endswith("/delete"):
            return PlainTextResponse("Deletion Not Available in Demo", 403)
        ip = request.client.host if request.client else "?"
        limit = 10 if path == "/login" else 30
        if _too_many((ip, path == "/login"), limit):
            return PlainTextResponse("Too many requests. Wait a minute.", 429)
    return await call_next(request)
