from datetime import datetime
from pydantic import BaseModel


class ProfileResponse(BaseModel):
    id: str
    username: str
    display_name: str | None
    total_score: int
    tiles_captured: int
    total_distance_m: float
    member_since: datetime
    rank: int | None  # from latest leaderboard snapshot


class LeaderboardEntry(BaseModel):
    rank: int
    user_id: str
    username: str
    display_name: str | None
    total_score: int
    tiles_captured: int


class LeaderboardResponse(BaseModel):
    period: str
    entries: list[LeaderboardEntry]
    my_rank: int | None
    snapshot_at: datetime | None


class TelemetryEvent(BaseModel):
    event_type: str
    payload: dict | None = None
    app_version: str | None = None
    platform: str | None = None
    occurred_at: datetime


class TelemetryBatchRequest(BaseModel):
    events: list[TelemetryEvent]
