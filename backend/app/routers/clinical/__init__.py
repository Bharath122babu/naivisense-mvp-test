from __future__ import annotations
from .alerts_concerns import alerts_router, concerns_router
from .goals_reviews import goals_router, reviews_router
from .payments_notifications import notifications_router, diet_requests_router, payments_router
from .attendance_verification import verification_router, attendance_router
from .reports_parent import reports_router, parent_router, settings_router
from .media_videos import videos_router, media_router

__all__ = [
    "alerts_router",
    "concerns_router",
    "goals_router",
    "reviews_router",
    "notifications_router",
    "diet_requests_router",
    "payments_router",
    "verification_router",
    "attendance_router",
    "reports_router",
    "parent_router",
    "settings_router",
    "videos_router",
    "media_router",
]
