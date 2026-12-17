"""Mede os endpoints técnicos da API local, sem dependências externas."""

import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from http.client import HTTPConnection, HTTPException
import json
import math
import platform
import sys
from time import perf_counter_ns

EXPECTED = {
    "/health": {"status": "ok"},
    "/ready": {"status": "ready"},
    "/v1/system/info": {"apiVersion": "v1"},
}


def percentiles(samples):
    """Percentis pela posição superior, sem interpolação."""
    values = sorted(samples)
    return {
        f"p{p}": round(values[math.ceil(p * len(values) / 100) - 1], 3) if values else None
        for p in (50, 95, 99)
    }


def request(connection, path):
    start = perf_counter_ns()
    try:
        connection.request("GET", path, headers={"Accept": "application/json"})
        response = connection.getresponse()
        data = response.read(16_385)
        elapsed_ms = (perf_counter_ns() - start) / 1_000_000
        status = str(response.status)
        if len(data) > 16_384:
            connection.close()
            return status, "too_large", elapsed_ms
        if response.status != 200:
            return status, "http_error", elapsed_ms
        if not response.getheader("X-Request-Id"):
            return status, "missing_request_id", elapsed_ms
        try:
            if json.loads(data) == EXPECTED[path]:
                return status, None, elapsed_ms
        except (ValueError, RecursionError):
            pass
        return status, "invalid_response", elapsed_ms
    except (OSError, HTTPException) as error:
        connection.close()
        return "transport", type(error).__name__, (perf_counter_ns() - start) / 1_000_000


def measure(pool, clients, path, count):
    def run_worker(index):
        return [request(clients[index], path) for _ in range(index, count, len(clients))]

    start = perf_counter_ns()
    results = [row for rows in pool.map(run_worker, range(len(clients))) for row in rows]
    elapsed = (perf_counter_ns() - start) / 1_000_000_000
    durations = [ms for _, error, ms in results if error is None]
    return {
        "requests": len(results),
        "successes": len(durations),
        "errors": dict(Counter(error for _, error, _ in results if error)),
        "statuses": dict(Counter(status for status, _, _ in results)),
        "success_latency_ms": percentiles(durations),
        "elapsed_seconds": round(elapsed, 6),
        "successes_per_second": round(len(durations) / elapsed, 2),
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--path", choices=EXPECTED, default="/ready")
    parser.add_argument("--port", type=int, default=8080)
    parser.add_argument("--warmup", type=int, default=100)
    parser.add_argument("--requests", type=int, default=500)
    parser.add_argument("--concurrency", type=int, default=4)
    parser.add_argument("--timeout", type=float, default=5.0, help="Timeout de socket em segundos")
    args = parser.parse_args(argv)
    for key, lower, upper in (
        ("port", 1, 65_535),
        ("requests", 1, 100_000),
        ("warmup", 0, 100_000),
        ("concurrency", 1, min(64, args.requests)),
        ("timeout", 0.01, 60),
    ):
        if not lower <= getattr(args, key) <= upper:
            parser.error(f"--{key} deve ficar entre {lower} e {upper}")

    metadata = {
        "utc": datetime.now(timezone.utc).isoformat(),
        "platform": platform.platform(),
        "architecture": platform.machine(),
        "python": platform.python_version(),
        "configuration": vars(args),
    }
    clients = [
        HTTPConnection("127.0.0.1", args.port, timeout=args.timeout)
        for _ in range(args.concurrency)
    ]
    try:
        with ThreadPoolExecutor(max_workers=args.concurrency) as pool:
            warmup = measure(pool, clients, args.path, args.warmup)
            sample = measure(pool, clients, args.path, args.requests)
    finally:
        for client in clients:
            client.close()
    print(json.dumps({**metadata, "warmup": warmup, "sample": sample}, indent=2))
    return int(bool(warmup["errors"] or sample["errors"]))


if __name__ == "__main__":
    sys.exit(main())
