from datetime import datetime
from pydantic import BaseModel, field_validator
from typing import Literal


class StartActivityRequest(BaseModel):
    start_lat: float
    start_lng: float
    client_app_version: str | None = None
    device_os: str | None = None


class ActivityResponse(BaseModel):
    id: str
    status: str
    started_at: datetime
    ended_at: datetime | None
    duration_s: int | None
    distance_m: float | None
    score_earned: int
    tiles_captured: int
    is_flagged: bool


class LocationPointInput(BaseModel):
    lat: float
    lng: float
    altitude_m: float | None = None
    accuracy_m: float | None = None
    speed_ms: float | None = None
    heading_deg: float | None = None
    recorded_at: datetime  # client timestamp — validated server-side

    @field_validator("lat")
    @classmethod
    def lat_range(cls, v: float) -> float:
        if not -90 <= v <= 90:
            raise ValueError("Invalid latitude")
        return v

    @field_validator("lng")
    @classmethod
    def lng_range(cls, v: float) -> float:
        if not -180 <= v <= 180:
            raise ValueError("Invalid longitude")
        return v


class SendLocationRequest(BaseModel):
    points: list[LocationPointInput]

    @field_validator("points")
    @classmethod
    def points_not_empty(cls, v: list) -> list:
        if len(v) == 0:
            raise ValueError("Points list cannot be empty")
        if len(v) > 500:
            raise ValueError("Max 500 points per batch")
        return v


class SendLocationResponse(BaseModel):
    accepted: int
    rejected: int
    fraud_signals: list[str]  # human-readable signals for debugging


class CapturableTile(BaseModel):
    h3_index: str
    center_lat: float
    center_lng: float
    dwell_seconds: int  # how long user has been in this tile
    is_eligible: bool   # meets min dwell requirement


class CapturableTilesResponse(BaseModel):
    tiles: list[CapturableTile]
    current_h3_index: str | None  # tile user is currently in


class CaptureRequest(BaseModel):
    h3_index: str
    activity_id: str


class CaptureResponse(BaseModel):
    success: bool
    h3_index: str
    score_awarded: int
    total_score: int
    message: str


class StopActivityRequest(BaseModel):
    end_lat: float | None = None
    end_lng: float | None = None


class StopActivityResponse(BaseModel):
    activity: ActivityResponse
    score_earned: int
    tiles_captured: int
    distance_m: float | None
    duration_s: int | None
    is_flagged: bool
