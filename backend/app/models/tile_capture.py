import uuid
from datetime import datetime

from sqlalchemy import String, Integer, Boolean, Float, ForeignKey, DateTime, Double
from sqlalchemy.orm import Mapped, mapped_column, relationship
from sqlalchemy.dialects.postgresql import UUID

from app.database import Base


class TileCapture(Base):
    __tablename__ = "tile_captures"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    activity_id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), ForeignKey("activities.id", ondelete="CASCADE"), nullable=False)
    h3_index: Mapped[str] = mapped_column(String(20), nullable=False)
    h3_resolution: Mapped[int] = mapped_column(Integer, default=9, nullable=False)
    captured_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=datetime.utcnow)
    score_awarded: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    dwell_seconds: Mapped[int] = mapped_column(Integer, default=0, nullable=False)
    is_valid: Mapped[bool] = mapped_column(Boolean, default=True, nullable=False)
    invalidated_reason: Mapped[str | None] = mapped_column(String(128))
    center_lat: Mapped[float | None] = mapped_column(Double)
    center_lng: Mapped[float | None] = mapped_column(Double)

    activity: Mapped["Activity"] = relationship(back_populates="tile_captures")  # noqa: F821
    user: Mapped["User"] = relationship()  # noqa: F821
