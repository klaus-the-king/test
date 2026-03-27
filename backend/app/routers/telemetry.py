from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.schemas.profile import TelemetryBatchRequest
from app.models.telemetry import TelemetryEvent as TelemetryEventModel

router = APIRouter(prefix="/telemetry", tags=["telemetry"])


@router.post("/events", status_code=204)
async def ingest_events(
    body: TelemetryBatchRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    """
    Ingest client telemetry events in batch.
    Fire-and-forget from the client — always returns 204.
    """
    for event in body.events[:100]:  # cap at 100 per batch
        te = TelemetryEventModel(
            user_id=current_user.id,
            event_type=event.event_type,
            payload=event.payload,
            app_version=event.app_version,
            platform=event.platform,
            occurred_at=event.occurred_at,
        )
        db.add(te)
    await db.commit()
