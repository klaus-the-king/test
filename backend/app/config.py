from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "postgresql+asyncpg://cycler:cycler@db:5432/cyclerdb"
    secret_key: str = "insecure-dev-key-replace-me"
    access_token_expire_minutes: int = 10080  # 7 days

    h3_resolution: int = 9
    min_tile_dwell_seconds: int = 30
    max_speed_ms: float = 20.0  # ~72 km/h — above this is flagged

    environment: str = "development"

    @property
    def is_dev(self) -> bool:
        return self.environment == "development"


settings = Settings()
