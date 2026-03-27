"""
Activity router — the core gameplay loop.

Endpoints:
  POST   /activity/start                — start a new session
  POST   /activity/{id}/location        — batch upload GPS points
  GET    /activity/{id}/capturable      — get eligible tiles to capture
  POST   /activity/{id}/capture         — capture a tile
  POST   /activity/{id}/stop            — end the session
  GET    /activity/{id}                 — get activity summary
"""
import uuid
from datetime import datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy import select, and_

from app.database import get_db
from app.middleware.auth import get_current_user
from app.models.user import User
from app.models.activity import Activity, ActivityStatus
from app.models.location_point import LocationPoint
from app.models.tile_capture import TileCapture
from app.models.fraud_flag import FraudFlag
from app.schemas.activity import (
    StartActivityRequest, ActivityResponse,
    SendLocationRequest, SendLocationResponse,
    CapturableTilesResponse, CapturableTile,
    CaptureRequest, CaptureResponse,
    StopActivityRequest, StopActivityResponse,
)
from app.services.h3_service import latlng_to_h3, h3_center, haversine_m
from app.services.fraud_service import analyze_location_batch, check_tile_capture, compute_dwell_seconds
from app.services.score_service import calculate_tile_score, calculate_activity_distance

router = APIRouter(prefix="/activity", tags=["activity"])


def _activity_response(a: Activity) -> ActivityResponse:
    return ActivityResponse(
        id=str(a.id),
        status=a.status.value,
        started_at=a.started_at,
        ended_at=a.ended_at,
        duration_s=a.duration_s,
        distance_m=a.distance_m,
        score_earned=a.score_earned,
        tiles_captured=a.tiles_captured,
        is_flagged=a.is_flagged,
    )


async def _get_active_activity(activity_id: str, user: User, db: AsyncSession) -> Activity:
    result = await db.execute(
        select(Activity).where(
            and_(Activity.id == uuid.UUID(activity_id), Activity.user_id == user.id)
        )
    )
    activity = result.scalar_one_or_none()
    if not activity:
        raise HTTPException(status_code=404, detail="Activity not found")
    if activity.status != ActivityStatus.active:
        raise HTTPException(status_code=400, detail=f"Activity is {activity.status.value}, not active")
    return activity


# ── POST /activity/start ─────────────────────────────────────────────────────

@router.post("/start", response_model=ActivityResponse, status_code=201)
async def start_activity(
    body: StartActivityRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    # Discard any stale active activity (shouldn't happen, but safety net)
    stale = await db.execute(
        select(Activity).where(
            and_(Activity.user_id == current_user.id, Activity.status == ActivityStatus.active)
        )
    )
    for s in stale.scalars().all():
        s.status = ActivityStatus.discarded

    activity = Activity(
        user_id=current_user.id,
        status=ActivityStatus.active,
        start_lat=body.start_lat,
        start_lng=body.start_lng,
        client_app_version=body.client_app_version,
        device_os=body.device_os,
    )
    db.add(activity)
    await db.commit()
    await db.refresh(activity)
    return _activity_response(activity)


# ── POST /activity/{id}/location ─────────────────────────────────────────────

@router.post("/{activity_id}/location", response_model=SendLocationResponse)
async def send_location(
    activity_id: str,
    body: SendLocationRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    activity = await _get_active_activity(activity_id, current_user, db)

    # Sort by client timestamp
    sorted_points = sorted(body.points, key=lambda p: p.recorded_at)

    # Enrich with H3 index
    enriched = [
        {
            "lat": p.lat,
            "lng": p.lng,
            "altitude_m": p.altitude_m,
            "accuracy_m": p.accuracy_m,
            "speed_ms": p.speed_ms,
            "heading_deg": p.heading_deg,
            "recorded_at": p.recorded_at,
            "h3_index": latlng_to_h3(p.lat, p.lng),
        }
        for p in sorted_points
    ]

    # Fraud analysis
    fraud_result = analyze_location_batch(enriched)

    # Persist points
    accepted = 0
    rejected = 0
    for i, p in enumerate(enriched):
        is_suspicious = i in fraud_result.suspicious_point_indices
        lp = LocationPoint(
            activity_id=activity.id,
            user_id=current_user.id,
            lat=p["lat"],
            lng=p["lng"],
            altitude_m=p.get("altitude_m"),
            accuracy_m=p.get("accuracy_m"),
            speed_ms=p.get("speed_ms"),
            heading_deg=p.get("heading_deg"),
            recorded_at=p["recorded_at"],
            h3_index=p["h3_index"],
            is_suspicious=is_suspicious,
        )
        db.add(lp)
        if is_suspicious:
            rejected += 1
        else:
            accepted += 1

    # Persist fraud flags
    for signal in fraud_result.signals:
        ff = FraudFlag(
            activity_id=activity.id,
            user_id=current_user.id,
            signal_type=signal.signal_type,
            severity=signal.severity,
            detail=signal.detail,
        )
        db.add(ff)

    # Update activity fraud score (rolling max — keep the worst seen)
    if fraud_result.fraud_score > activity.fraud_score:
        activity.fraud_score = fraud_result.fraud_score
        activity.is_flagged = fraud_result.is_flagged

    await db.commit()

    return SendLocationResponse(
        accepted=accepted,
        rejected=rejected,
        fraud_signals=[s.signal_type.value for s in fraud_result.signals],
    )


# ── GET /activity/{id}/capturable ────────────────────────────────────────────

@router.get("/{activity_id}/capturable", response_model=CapturableTilesResponse)
async def get_capturable_tiles(
    activity_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    activity = await _get_active_activity(activity_id, current_user, db)

    # Load all non-suspicious location points for this activity
    result = await db.execute(
        select(LocationPoint)
        .where(
            and_(
                LocationPoint.activity_id == activity.id,
                LocationPoint.is_suspicious == False,  # noqa: E712
            )
        )
        .order_by(LocationPoint.recorded_at)
    )
    points = result.scalars().all()

    if not points:
        return CapturableTilesResponse(tiles=[], current_h3_index=None)

    # Already captured in this activity
    captured_result = await db.execute(
        select(TileCapture.h3_index).where(TileCapture.activity_id == activity.id)
    )
    already_captured = {row[0] for row in captured_result.all()}

    # Build dwell map: h3_index → total dwell seconds
    points_dicts = [
        {"lat": p.lat, "lng": p.lng, "recorded_at": p.recorded_at, "h3_index": p.h3_index}
        for p in points
    ]
    unique_tiles = {p.h3_index for p in points if p.h3_index}

    tiles = []
    for h3_idx in unique_tiles:
        if h3_idx in already_captured:
            continue
        dwell = compute_dwell_seconds(h3_idx, points_dicts)
        lat, lng = h3_center(h3_idx)
        tiles.append(CapturableTile(
            h3_index=h3_idx,
            center_lat=lat,
            center_lng=lng,
            dwell_seconds=dwell,
            is_eligible=dwell >= 30,  # settings.min_tile_dwell_seconds
        ))

    # Current tile: last known point
    current_h3 = points[-1].h3_index if points else None

    return CapturableTilesResponse(tiles=tiles, current_h3_index=current_h3)


# ── POST /activity/{id}/capture ──────────────────────────────────────────────

@router.post("/{activity_id}/capture", response_model=CaptureResponse)
async def capture_tile(
    activity_id: str,
    body: CaptureRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    activity = await _get_active_activity(activity_id, current_user, db)

    # Check if already captured in this activity
    existing = await db.execute(
        select(TileCapture).where(
            and_(
                TileCapture.activity_id == activity.id,
                TileCapture.h3_index == body.h3_index,
            )
        )
    )
    already_captured = existing.scalar_one_or_none() is not None

    # Load points for dwell computation
    pts_result = await db.execute(
        select(LocationPoint)
        .where(
            and_(
                LocationPoint.activity_id == activity.id,
                LocationPoint.h3_index == body.h3_index,
                LocationPoint.is_suspicious == False,  # noqa: E712
            )
        )
        .order_by(LocationPoint.recorded_at)
    )
    pts = pts_result.scalars().all()
    points_dicts = [{"lat": p.lat, "lng": p.lng, "recorded_at": p.recorded_at, "h3_index": p.h3_index} for p in pts]
    dwell_s = compute_dwell_seconds(body.h3_index, points_dicts)

    is_valid, reason, fraud_signal = check_tile_capture(body.h3_index, dwell_s, already_captured)

    if fraud_signal:
        ff = FraudFlag(
            activity_id=activity.id,
            user_id=current_user.id,
            signal_type=fraud_signal.signal_type,
            severity=fraud_signal.severity,
            detail=fraud_signal.detail,
        )
        db.add(ff)

    if not is_valid:
        await db.commit()
        return CaptureResponse(
            success=False,
            h3_index=body.h3_index,
            score_awarded=0,
            total_score=current_user.total_score,
            message=reason or "Capture rejected",
        )

    score = calculate_tile_score(dwell_s)
    lat, lng = h3_center(body.h3_index)

    capture = TileCapture(
        user_id=current_user.id,
        activity_id=activity.id,
        h3_index=body.h3_index,
        score_awarded=score,
        dwell_seconds=dwell_s,
        is_valid=True,
        center_lat=lat,
        center_lng=lng,
    )
    db.add(capture)

    # Update activity and user stats
    activity.score_earned += score
    activity.tiles_captured += 1
    current_user.total_score += score
    current_user.tiles_captured += 1

    await db.commit()

    return CaptureResponse(
        success=True,
        h3_index=body.h3_index,
        score_awarded=score,
        total_score=current_user.total_score,
        message=f"Tile captured! +{score} pts",
    )


# ── POST /activity/{id}/stop ─────────────────────────────────────────────────

@router.post("/{activity_id}/stop", response_model=StopActivityResponse)
async def stop_activity(
    activity_id: str,
    body: StopActivityRequest,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    activity = await _get_active_activity(activity_id, current_user, db)

    now = datetime.now(timezone.utc)
    duration_s = int((now - activity.started_at.replace(tzinfo=timezone.utc)).total_seconds())

    # Compute distance from stored points
    pts_result = await db.execute(
        select(LocationPoint)
        .where(
            and_(
                LocationPoint.activity_id == activity.id,
                LocationPoint.is_suspicious == False,  # noqa: E712
            )
        )
        .order_by(LocationPoint.recorded_at)
    )
    pts = pts_result.scalars().all()
    pts_dicts = [{"lat": p.lat, "lng": p.lng, "is_suspicious": p.is_suspicious} for p in pts]
    distance_m = calculate_activity_distance(pts_dicts)

    activity.status = ActivityStatus.completed
    activity.ended_at = now
    activity.duration_s = duration_s
    activity.distance_m = distance_m
    current_user.total_distance_m += distance_m

    await db.commit()
    await db.refresh(activity)

    return StopActivityResponse(
        activity=_activity_response(activity),
        score_earned=activity.score_earned,
        tiles_captured=activity.tiles_captured,
        distance_m=distance_m,
        duration_s=duration_s,
        is_flagged=activity.is_flagged,
    )


# ── GET /activity/{id} ───────────────────────────────────────────────────────

@router.get("/{activity_id}", response_model=ActivityResponse)
async def get_activity(
    activity_id: str,
    current_user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    result = await db.execute(
        select(Activity).where(
            and_(Activity.id == uuid.UUID(activity_id), Activity.user_id == current_user.id)
        )
    )
    activity = result.scalar_one_or_none()
    if not activity:
        raise HTTPException(status_code=404, detail="Activity not found")
    return _activity_response(activity)
