"""Bound pending HTTP work before it queues for threads/database connections.

These are per-worker resource slots, not per-user quotas. Deployment-wide limits
also require the configured worker/replica budget and shared action allowances.
"""
from contextlib import contextmanager
import threading
from ..errors import AppError


class RequestAdmission:
    def __init__(self, active, write_reserve):
        self.capacity=active
        self.write_reserve=write_reserve
        self.active=0
        self.reserved=0
        self.rejected=0
        self._lock=threading.Lock()

    @contextmanager
    def enter(self, method):
        reserved=False
        with self._lock:
            if self.active<self.capacity:
                self.active+=1
            elif method not in {'GET','HEAD','OPTIONS'} and self.reserved<self.write_reserve:
                self.reserved+=1;reserved=True
            else:
                self.rejected+=1
                raise AppError(503,'SERVER_BUSY','The service is busy. Please retry shortly.',retryable=True)
        try:yield
        finally:
            with self._lock:
                if reserved:self.reserved-=1
                else:self.active-=1
