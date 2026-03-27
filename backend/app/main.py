from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.config import settings
from app.routers import auth, activity, profile, leaderboard, telemetry

app = FastAPI(
    title="Cycler API",
    version="0.1.0",
    docs_url="/docs" if settings.is_dev else None,
    redoc_url="/redoc" if settings.is_dev else None,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"] if settings.is_dev else [],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(auth.router)
app.include_router(activity.router)
app.include_router(profile.router)
app.include_router(leaderboard.router)
app.include_router(telemetry.router)


@app.get("/health")
async def health():
    return {"status": "ok", "version": "0.1.0"}
