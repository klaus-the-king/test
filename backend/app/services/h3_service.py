"""
H3 tile logic for CYCLER.

Resolution 9 tiles:
  - Average edge length: ~174m
  - Average area: ~0.1 km²
  - Good for pedestrian/cyclist movement granularity

Resolution 10 would be ~66m — more granular, more tiles per session.
Resolution 8 would be ~461m — too coarse for MVP.

Decision: stick with 9 for MVP. Make it configurable.
"""
import math
from typing import Optional

import h3

from app.config import settings


def latlng_to_h3(lat: float, lng: float, resolution: int | None = None) -> str:
    """Convert a lat/lng coordinate to an H3 cell index."""
    res = resolution or settings.h3_resolution
    return h3.latlng_to_cell(lat, lng, res)


def h3_center(h3_index: str) -> tuple[float, float]:
    """Return (lat, lng) center of an H3 cell."""
    lat, lng = h3.cell_to_latlng(h3_index)
    return lat, lng


def h3_boundary(h3_index: str) -> list[tuple[float, float]]:
    """Return the polygon boundary of a tile as list of (lat, lng)."""
    return h3.cell_to_boundary(h3_index)


def h3_boundary_geojson(h3_index: str) -> dict:
    """Return tile boundary as GeoJSON polygon (lng, lat order for MapLibre)."""
    boundary = h3_boundary(h3_index)
    coords = [[lng, lat] for lat, lng in boundary]
    coords.append(coords[0])  # close the ring
    return {"type": "Polygon", "coordinates": [coords]}


def haversine_m(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Distance in meters between two coordinates."""
    R = 6_371_000  # Earth radius in meters
    phi1, phi2 = math.radians(lat1), math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lng2 - lng1)
    a = math.sin(dphi / 2) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2) ** 2
    return R * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a))


def speed_between_points(
    lat1: float, lng1: float, t1_epoch: float,
    lat2: float, lng2: float, t2_epoch: float,
) -> Optional[float]:
    """
    Compute speed in m/s between two consecutive location points.
    Returns None if time delta is 0 or negative.
    """
    dt = t2_epoch - t1_epoch
    if dt <= 0:
        return None
    dist = haversine_m(lat1, lng1, lat2, lng2)
    return dist / dt


def get_neighbor_tiles(h3_index: str, rings: int = 1) -> set[str]:
    """Return all tiles within `rings` k-rings of a given tile."""
    return h3.grid_disk(h3_index, rings)
