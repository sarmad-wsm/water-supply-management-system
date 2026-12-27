from fastapi import APIRouter, Depends

from .. import db
from ..auth import current_user
from ..edit_utils import customers_in_region

router = APIRouter(prefix="/api", tags=["lookups"])


@router.get("/customers")
def customers_by_region(region_id: int | None = None, user: dict = Depends(current_user)):
    with db.pool.connection() as conn:
        return customers_in_region(conn, region_id)