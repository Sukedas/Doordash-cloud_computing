"""PostgreSQL access for the S-06 Order Service.

One connection is kept per Lambda execution environment and reused across
invocations. Any network-level failure (connection refused, timeout, server
shutting down during a reboot or Multi-AZ failover) is converted into
``DatabaseUnavailable`` so the handlers can answer ``503 Retry-After`` instead of
crashing (Scenario C of the resilience analysis).
"""
from __future__ import annotations

import os
import socket
import ssl
from contextlib import contextmanager
from pathlib import Path

import pg8000.native
from pg8000.exceptions import DatabaseError, InterfaceError

# SQLSTATE classes/codes that mean "the server is not usable right now".
_UNAVAILABLE_SQLSTATES = ("08", "57P01", "57P02", "57P03", "53300")

_conn: pg8000.native.Connection | None = None


class DatabaseUnavailable(Exception):
    """The order database cannot be reached or is restarting."""


def sqlstate(exc: BaseException) -> str:
    if isinstance(exc, DatabaseError) and exc.args and isinstance(exc.args[0], dict):
        return str(exc.args[0].get("C", ""))
    return ""


def _is_unavailable(exc: BaseException) -> bool:
    if isinstance(exc, (InterfaceError, OSError, socket.timeout)):
        return True
    code = sqlstate(exc)
    return any(code.startswith(prefix) for prefix in _UNAVAILABLE_SQLSTATES)


def _ssl_context() -> ssl.SSLContext | None:
    mode = os.environ.get("DB_SSL", "require").lower()
    if mode == "disable":
        return None
    bundle = Path(__file__).with_name("rds-global-bundle.pem")
    if bundle.exists():
        # Full verification against the RDS certificate authorities (setup.sh downloads it).
        return ssl.create_default_context(cafile=str(bundle))
    if mode == "verify":
        return ssl.create_default_context()
    # Encrypted in transit; server identity not pinned (lab fallback when the bundle is absent).
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    return ctx


def reset() -> None:
    global _conn
    if _conn is not None:
        try:
            _conn.close()
        except Exception:  # noqa: BLE001 - the socket may already be gone
            pass
    _conn = None


def connect() -> pg8000.native.Connection:
    global _conn
    if _conn is not None:
        return _conn
    try:
        _conn = pg8000.native.Connection(
            user=os.environ["DB_USER"],
            password=os.environ["DB_PASSWORD"],
            host=os.environ["DB_HOST"],
            port=int(os.environ.get("DB_PORT", "5432")),
            database=os.environ.get("DB_NAME", "orders"),
            ssl_context=_ssl_context(),
            timeout=float(os.environ.get("DB_TIMEOUT_SECONDS", "3")),
            application_name=os.environ.get("SERVICE_NAME", "order-service"),
        )
    except Exception as exc:  # noqa: BLE001
        _conn = None
        raise DatabaseUnavailable(f"connect failed: {exc}") from exc
    return _conn


def ping() -> None:
    """Cheap liveness probe used before side effects (payment authorization)."""
    try:
        connect().run("SELECT 1")
    except DatabaseUnavailable:
        raise
    except Exception as exc:  # noqa: BLE001
        reset()
        # A stale pooled connection is retried once on a fresh connection.
        try:
            connect().run("SELECT 1")
        except Exception as exc2:  # noqa: BLE001
            reset()
            raise DatabaseUnavailable(str(exc2)) from exc


@contextmanager
def transaction():
    """Run a block in one ACID transaction; translate availability errors."""
    con = connect()
    try:
        con.run("START TRANSACTION")
        yield con
        con.run("COMMIT")
    except Exception as exc:
        unavailable = _is_unavailable(exc)
        if unavailable:
            reset()
        else:
            try:
                con.run("ROLLBACK")
            except Exception:  # noqa: BLE001
                reset()
        if unavailable:
            raise DatabaseUnavailable(str(exc)) from exc
        raise


def query(sql: str, **params):
    """Single read-only statement outside an explicit transaction."""
    con = connect()
    try:
        rows = con.run(sql, **params)
        cols = [c["name"] for c in (con.columns or [])]
        return [dict(zip(cols, r)) for r in rows]
    except Exception as exc:
        if _is_unavailable(exc):
            reset()
            raise DatabaseUnavailable(str(exc)) from exc
        raise


def rows_as_dicts(con: pg8000.native.Connection, rows):
    cols = [c["name"] for c in (con.columns or [])]
    return [dict(zip(cols, r)) for r in rows]


def is_unique_violation(exc: BaseException) -> bool:
    return sqlstate(exc) == "23505"
