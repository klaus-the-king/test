from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select

from app.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.leaderboard import LeaderboardSnapshot
from app.schemas.profile import ProfileResponse

router = APIRouter(prefix="/profile", tags=["profile"])


@router.get("/me", response_model=ProfileResponse)
async def get_my_profile(
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Get rank from latest snapshot
    snap = await db.execute(
        select(LeaderboardSnapshot)
        .where(
            (LeaderboardSnapshot.user_id == current_user.id) &
            (LeaderboardSnapshot.period == "all_time")
        )
        .order_by(LeaderboardSnapshot.snapshot_at.desc())
        .limit(1)
    )
    snapshot = snap.scalar_one_or_none()

    return ProfileResponse(
        id=str(current_user.id),
        username=current_user.username,
        display_name=current_user.display_name,
        total_score=current_user.total_score,
        tiles_captured=current_user.tiles_captured,
        total_distance_m=current_user.total_distance_m,
        member_since=current_user.created_at,
        rank=snapshot.rank if snapshot else None,
    )
