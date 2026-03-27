import uuid
from datetime import datetime

from sqlalchemy import String, Integer, Float, Boolean, ForeignKey, DateTime, Enum as PgEnum
from sqlalchemy.orm import Mapped, mapped_column, relationship
from sqlalchemy.dialects.postgresql import UUID
import enum

from app.database import Base


class ActivityStatus(str, enum.Enum):
    active = "active"
    completed = "completed"
    discarded = "discarded"


class Activity(Base):
    __tablename__ = "activities"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    status: Mapped[ActivityStatus] = mapped_column(PgEnum(ActivityStatus, name="activity_status"), default=ActivityStatus.active, nullable=False)
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=datetime.utcnow, nullable=False)
    ended_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    duration_s: Mapped[int | None] = mapped_column(Integer)
    distance_m: Mapped[float | None] = mapped_column(Float)
    score_earned: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    tiles_captured: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    start_lat: Mapped[float | None] = mapped_column(Float)
    start_lng: Mapped[float | None] = mapped_column(Float)
    fraud_score: Mapped[float] = mapped_column(Float, default=0.0, nullable=False)
    is_flagged: Mapped[bool] = mapped_column(Boolean, default=False, nullable=False)
    client_app_version: Mapped[str | None] = mapped_column(String(16))
    device_os: Mapped[str | None] = mapped_column(String(32))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=datetime.utcnow)

    user: Mapped["User"] = relationship(back_populates="activities")  # noqa: F821
    location_points: Mapped[list["LocationPoint"]] = relationship(back_populates="activity", cascade="all, delete-orphan")  # noqa: F821
    tile_captures: Mapped[list["TileCapture"]] = relationship(back_populates="activity", cascade="all, delete-orphan")  # noqa: F821
    fraud_flags: Mapped[list["FraudFlag"]] = relationship(back_populates="activity", cascade="all, delete-orphan")  # noqa: F821
