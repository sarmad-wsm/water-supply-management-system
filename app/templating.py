from fastapi.templating import Jinja2Templates
templates = Jinja2Templates(directory="app/templates")
from .config import settings
templates.env.globals["demo_mode"] = settings.demo_mode
