"""
Antifraude MVP — pragmático, não acadêmico.

Sinais verificados:
1. impossible_speed   — velocidade entre pontos > MAX_SPEED_MS
2. gps_jump           — salto de distância > 500m em < 5s
3. low_accuracy       — accuracy_m > 100m (GPS muito ruim)
4. teleport           — mudança de H3 tile sem pontos intermediários
5. no_dwell           — captura sem permanência mínima no tile
6. duplicate_capture  — tentativa de captura de tile já capturado na sessão

Fraud score: soma ponderada de severidades dos sinais.
Score >= 0.6 → activity.is_flagged = True
Score >= 0.9 → captures invalidadas automaticamente
"""
from datetime import datetime
from dataclasses import dataclass, field
from typing import Optional

from app.config import settings
from app.services.h3_service import haversine_m, speed_between_points, latlng_to_h3
from app.models.fraud_flag import FraudSignalType


MAX_GPS_JUMP_M = 500      # meters — teleport if jumped more than this
MAX_GPS_JUMP_SECS = 5.0   # in this time window
MAX_ACCURACY_M = 100.0    # GPS accuracy threshold
AUTO_INVALIDATE_THRESHOLD = 0.9
FLAG_THRESHOLD = 0.6


@dataclass
class FraudSignal:
    signal_type: FraudSignalType
    severity: float
    detail: dict
    point_index: Optional[int] = None  # index in the submitted batch


@dataclass
class FraudAnalysisResult:
    signals: list[FraudSignal] = field(default_factory=list)
    fraud_score: float = 0.0
    is_flagged: bool = False
    auto_invalidate: bool = False
    suspicious_point_indices: set[int] = field(default_factory=set)

    def add_signal(self, signal: FraudSignal):
        self.signals.append(signal)
        if signal.point_index is not None:
            self.suspicious_point_indices.add(signal.point_index)

    def finalize(self):
        if not self.signals:
            self.fraud_score = 0.0
        else:
            # Weighted average, capped at 1.0
            total_severity = sum(s.severity for s in self.signals)
            # More signals = higher score, but diminishing returns
            self.fraud_score = min(1.0, total_severity / max(1, len(self.signals)) * (1 + len(self.signals) * 0.1))
        self.is_flagged = self.fraud_score >= FLAG_THRESHOLD
        self.auto_invalidate = self.fraud_score >= AUTO_INVALIDATE_THRESHOLD


def analyze_location_batch(
    points: list[dict],  # [{lat, lng, speed_ms, accuracy_m, recorded_at (datetime), h3_index}, ...]
    existing_h3_indices: set[str] | None = None,  # already captured in this activity
) -> FraudAnalysisResult:
    """
    Analyze a batch of location points for fraud signals.
    Points must be sorted by recorded_at ascending.
    """
    result = FraudAnalysisResult()

    if len(points) < 2:
        return result

    prev = points[0]

    for i, curr in enumerate(points[1:], start=1):
        t_prev = prev["recorded_at"].timestamp()
        t_curr = curr["recorded_at"].timestamp()
        dt = t_curr - t_prev

        # --- Signal: impossible speed ---
        if dt > 0:
            speed = speed_between_points(
                prev["lat"], prev["lng"], t_prev,
                curr["lat"], curr["lng"], t_curr,
            )
            if speed is not None and speed > settings.max_speed_ms:
                result.add_signal(FraudSignal(
                    signal_type=FraudSignalType.impossible_speed,
                    severity=min(1.0, speed / settings.max_speed_ms - 0.5),
                    detail={"computed_speed_ms": round(speed, 2), "max_allowed": settings.max_speed_ms, "dt_s": round(dt, 1)},
                    point_index=i,
                ))

        # --- Signal: GPS jump ---
        dist = haversine_m(prev["lat"], prev["lng"], curr["lat"], curr["lng"])
        if dist > MAX_GPS_JUMP_M and dt < MAX_GPS_JUMP_SECS:
            result.add_signal(FraudSignal(
                signal_type=FraudSignalType.gps_jump,
                severity=0.8,
                detail={"distance_m": round(dist, 1), "dt_s": round(dt, 2)},
                point_index=i,
            ))

        # --- Signal: teleport (large jump, more time but still abnormal) ---
        if dist > 1000 and dt < 60:
            result.add_signal(FraudSignal(
                signal_type=FraudSignalType.teleport,
                severity=0.9,
                detail={"distance_m": round(dist, 1), "dt_s": round(dt, 1)},
                point_index=i,
            ))

        # --- Signal: low GPS accuracy ---
        acc = curr.get("accuracy_m")
        if acc is not None and acc > MAX_ACCURACY_M:
            result.add_signal(FraudSignal(
                signal_type=FraudSignalType.low_accuracy,
                severity=0.3,
                detail={"accuracy_m": round(acc, 1)},
                point_index=i,
            ))

        prev = curr

    result.finalize()
    return result


def check_tile_capture(
    h3_index: str,
    dwell_seconds: int,
    already_captured_in_activity: bool,
) -> tuple[bool, str | None, FraudSignal | None]:
    """
    Validate a tile capture attempt.
    Returns (is_valid, rejection_reason, fraud_signal_if_any)
    """
    if already_captured_in_activity:
        return False, "Tile already captured in this activity", FraudSignal(
            signal_type=FraudSignalType.duplicate_capture,
            severity=0.7,
            detail={"h3_index": h3_index},
        )

    if dwell_seconds < settings.min_tile_dwell_seconds:
        return False, f"Insufficient dwell time ({dwell_seconds}s < {settings.min_tile_dwell_seconds}s required)", FraudSignal(
            signal_type=FraudSignalType.no_dwell,
            severity=0.6,
            detail={"dwell_seconds": dwell_seconds, "required": settings.min_tile_dwell_seconds, "h3_index": h3_index},
        )

    return True, None, None


def compute_dwell_seconds(
    h3_index: str,
    points: list[dict],  # sorted by recorded_at, with h3_index pre-computed
) -> int:
    """
    Compute how many seconds the user was within a given H3 tile,
    based on location point timestamps.
    """
    tile_timestamps = [
        p["recorded_at"].timestamp()
        for p in points
        if p.get("h3_index") == h3_index
    ]
    if len(tile_timestamps) < 2:
        return 0
    return int(max(tile_timestamps) - min(tile_timestamps))
