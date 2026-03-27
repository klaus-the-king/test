"""
Score engine MVP.

Simple model that's easy to tune:
  - Base points per tile capture: 100
  - Dwell bonus: +1 point per second above minimum (capped at 60s extra)
  - First capture of tile ever (by anyone): +50 bonus  ← skip for MVP, add later
  - Fraud-adjusted: if tile is invalidated, score is revoked

Score is stored on tile_capture.score_awarded and aggregated on:
  - activity.score_earned
  - user.total_score
"""
from app.config import settings

BASE_TILE_SCORE = 100
DWELL_BONUS_PER_SECOND = 1
MAX_DWELL_BONUS_SECONDS = 60  # cap bonus at 60 extra seconds


def calculate_tile_score(dwell_seconds: int) -> int:
    """
    Calculate score for capturing a tile.
    dwell_seconds: total time spent in tile (validated already)
    """
    base = BASE_TILE_SCORE
    extra_dwell = max(0, dwell_seconds - settings.min_tile_dwell_seconds)
    bonus = min(extra_dwell, MAX_DWELL_BONUS_SECONDS) * DWELL_BONUS_PER_SECOND
    return base + bonus


def calculate_activity_distance(points: list[dict]) -> float:
    """
    Compute total distance of an activity from location points.
    Uses haversine between consecutive valid (non-suspicious) points.
    """
    from app.services.h3_service import haversine_m

    valid_points = [p for p in points if not p.get("is_suspicious", False)]
    if len(valid_points) < 2:
        return 0.0

    total = 0.0
    for i in range(1, len(valid_points)):
        p1, p2 = valid_points[i - 1], valid_points[i]
        total += haversine_m(p1["lat"], p1["lng"], p2["lat"], p2["lng"])
    return round(total, 2)
