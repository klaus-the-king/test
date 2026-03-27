import enum
from datetime import datetime

from sqlalchemy import Float, String, ForeignKey, DateTime, Enum as PgEnum, BigInteger
from sqlalchemy.dialects.postgresql import UUID, JSONB
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.database import Base


class FraudSignalType(str, enum.Enum):
    impossible_speed = "impossible_speed"
    gps_jump = "gps_jump"
    no_dwell = "no_dwell"
    inconsistent_track = "inconsistent_track"
    duplicate_capture = "duplicate_capture"
    low_accuracy = "low_accuracy"
    teleport = "teleport"


class FraudFlag(Base):
    __tablename__ = "fraud_flags"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)
    activity_id: Mapped[str] = mapped_column(UUID(as_uuid=True), ForeignKey("activities.id", ondelete="CASCADE"), nullable=False)
    user_id: Mapped[str] = mapped_column(UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    signal_type: Mapped[FraudSignalType] = mapped_column(PgEnum(FraudSignalType, name="fraud_signal_type"), nullable=False)
    severity: Mapped[float] = mapped_column(Float, default=0.5, nullable=False)
    detail: Mapped[dict | None] = mapped_column(JSONB)
    location_point_id: Mapped[int | None] = mapped_column(BigInteger, ForeignKey("location_points.id"))
    tile_capture_id: Mapped[str | None] = mapped_column(UUID(as_uuid=True), ForeignKey("tile_captures.id"))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=datetime.utcnow)

    activity: Mapped["Activity"] = relationship(back_populates="fraud_flags")  # noqa: F821
