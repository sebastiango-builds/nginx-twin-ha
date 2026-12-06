import asyncio
import os

from fastapi import FastAPI, Request, Response

BACKEND_ID = os.getenv("BACKEND_ID", "unknown")
app = FastAPI()


def ident():
    return {"service": "api", "backend": BACKEND_ID}


@app.get("/health")
def health():
    return {"status": "ok", **ident()}


@app.get("/api/")
def api_root():
    return ident()


@app.get("/api/whoami")
def whoami(request: Request):
    return {
        **ident(),
        "path": request.url.path,
        "client": request.client.host,
        "headers": dict(request.headers),
    }


@app.get("/api/slow")
async def slow(seconds: float = 5):
    seconds = max(0, min(seconds, 30))
    await asyncio.sleep(seconds)
    return {**ident(), "slept": seconds}


@app.get("/api/fail")
def fail(response: Response):
    response.status_code = 500
    return {**ident(), "error": "simulated failure"}
