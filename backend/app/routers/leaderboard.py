from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, text

from app.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.leaderboard import LeaderboardSnapshot
from app.schemas.profile import LeaderboardResponse, LeaderboardEntry

router = APIRouter(prefix="/leaderboard", tags=["leaderboard"])


@router.get("", response_model=LeaderboardResponse)
async def get_leaderboard(
    period: str = Query("all_time", pattern="^(all_time|weekly)$"),
    limit: int = Query(50, ge=1, le=200),
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Get latest snapshot timestamp
    latest_snap = await db.execute(
        select(LeaderboardSnapshot.snapshot_at)
        .where(LeaderboardSnapshot.period == period)
        .order_by(LeaderboardSnapshot.snapshot_at.desc())
        .limit(1)
    )
    snapshot_at = latest_snap.scalar_one_or_none()

    if not snapshot_at:
        # No snapshot yet — return live ranking (up to 50, acceptable for early MVP)
        live = await db.execute(
            select(User)
            .where(User.is_banned == False)  # noqa: E712
            .order_by(User.total_score.desc())
            .limit(limit)
        )
        users = live.scalars().all()
        entries = [
            LeaderboardEntry(
                rank=i + 1,
                user_id=str(u.id),
                username=u.username,
                display_name=u.display_name,
                total_score=u.total_score,
                tiles_captured=u.tiles_captured,
            )
            for i, u in enumerate(users)
        ]
        my_rank = next((e.rank for e in entries if e.user_id == str(current_user.id)), None)
        return LeaderboardResponse(period=period, entries=entries, my_rank=my_rank, snapshot_at=None)

    # Use snapshot
    result = await db.execute(
        select(LeaderboardSnapshot)
        .where(
            (LeaderboardSnapshot.period == period) &
            (LeaderboardSnapshot.snapshot_at == snapshot_at)
        )
        .order_by(LeaderboardSnapshot.rank)
        .limit(limit)
    )
    snapshots = result.scalars().all()
    entries = [
        LeaderboardEntry(
            rank=s.rank,
            user_id=str(s.user_id),
            username=s.username,
            display_name=s.display_name,
            total_score=s.total_score,
            tiles_captured=s.tiles_captured,
        )
        for s in snapshots
    ]
    my_rank = next((e.rank for e in entries if e.user_id == str(current_user.id)), None)
    return LeaderboardResponse(period=period, entries=entries, my_rank=my_rank, snapshot_at=snapshot_at)


@router.post("/refresh", include_in_schema=False)
async def refresh_leaderboard(db: AsyncSession = Depends(get_db)):
    """Internal endpoint to refresh leaderboard. Call from cron/background job."""
    await db.execute(text("SELECT refresh_leaderboard_all_time()"))
    await db.commit()
    return {"status": "ok"}
