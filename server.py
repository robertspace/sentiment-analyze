"""
Vietnamese Sentiment Analysis API

Endpoints:
- POST /analyze - Analyze conversation sentiment (CSAT 1-5 of the latest customer message)
- GET /health - Health check

Usage:
    uvicorn server:app --host 0.0.0.0 --port 8100
"""

import os
import threading
import time
from typing import Literal, Optional

import torch
from fastapi import FastAPI, HTTPException
from fastapi.responses import JSONResponse
from pydantic import BaseModel
from transformers import AutoModelForSequenceClassification, AutoTokenizer


class UTF8JSONResponse(JSONResponse):
    # Without an explicit charset, Windows PowerShell 5.1 decodes Vietnamese text as Latin-1.
    media_type = "application/json; charset=utf-8"


app = FastAPI(
    default_response_class=UTF8JSONResponse,
    title="Sentiment Analyze API",
    description="Vietnamese CSAT Sentiment Analysis",
    version="2.0.0"
)

CPU_COUNT = os.cpu_count() or 2
torch.set_num_threads(CPU_COUNT)

# FastAPI runs this sync endpoint on a threadpool that fans out to 40 threads.
# Concurrent inference grew the heap to 2.6GB and glibc never gave it back,
# which filled swap and froze the host. Beyond one inference per core there is
# no throughput left to win anyway: 8-way concurrency measured 10.2 req/s
# against 9.3 req/s sequential, for 2GB more resident memory.
_inference_slots = threading.Semaphore(CPU_COUNT)

# Load model from local directory (bundled via Git LFS)
MODEL_PATH = os.path.join(os.path.dirname(__file__), "model")

print(f"Loading model from: {MODEL_PATH}")
start = time.time()
tokenizer = AutoTokenizer.from_pretrained(MODEL_PATH, local_files_only=True, use_fast=True)
model = AutoModelForSequenceClassification.from_pretrained(MODEL_PATH, local_files_only=True).eval()
if int(model.config.num_labels) != 5:
    raise RuntimeError(f"{MODEL_PATH} is not a five-score CSAT checkpoint (num_labels={model.config.num_labels})")
print(f"Model loaded in {time.time() - start:.1f}s")

# Serialization contract shared with training: role prefixes, target marker,
# 384-token budget with the target kept first and the newest history filling
# the rest (a partially kept oldest message keeps its role and content tail).
MAX_MESSAGES = 20
MAX_LENGTH = 384
TARGET_PREFIX = "Tin nhắn khách hàng cần chấm: "
ROLE_PREFIXES = {"customer": "Khách hàng: ", "agent": "Nhân viên: "}


class ContractError(ValueError):
    """Raised when a conversation cannot be encoded within the training contract."""


def _tokens(text: str) -> list[int]:
    return [int(token) for token in tokenizer.encode(text, add_special_tokens=False)]


def encode_conversation(conversation: list[dict]) -> dict:
    target = conversation[-1]
    budget = MAX_LENGTH - int(tokenizer.num_special_tokens_to_add(pair=False))
    marker_tokens = _tokens(TARGET_PREFIX)
    target_content_tokens = _tokens(target["content"].strip())
    if not target_content_tokens:
        raise ContractError("target content produced no tokenizer tokens")
    target_tokens = marker_tokens + target_content_tokens[-(budget - len(marker_tokens)):]
    remaining = budget - len(target_tokens)

    retained_reversed = []
    for message in reversed(conversation[:-1]):
        prefix_tokens = _tokens(ROLE_PREFIXES[message["role"]])
        content_tokens = _tokens(message["content"].strip())
        full = prefix_tokens + content_tokens
        if len(full) <= remaining:
            retained_reversed.append(full)
            remaining -= len(full)
            continue
        if remaining > len(prefix_tokens):
            retained_reversed.append(prefix_tokens + content_tokens[-(remaining - len(prefix_tokens)):])
        break

    body = [token for tokens in reversed(retained_reversed) for token in tokens] + target_tokens
    prepared = tokenizer.prepare_for_model(
        body, add_special_tokens=True, max_length=MAX_LENGTH, truncation=False, return_attention_mask=True
    )
    if len(prepared["input_ids"]) > MAX_LENGTH:
        raise ContractError("tokenizer produced an over-budget encoding")
    return {"input_ids": [int(t) for t in prepared["input_ids"]], "attention_mask": [int(t) for t in prepared["attention_mask"]]}


# Request/Response models
class ConversationMessage(BaseModel):
    role: Literal["customer", "agent"]
    content: str


class AnalyzeRequest(BaseModel):
    # Chronological context ending with the customer message to score (max 20).
    conversation: Optional[list[ConversationMessage]] = None
    # Customer messages only, oldest first; used when `conversation` is absent.
    messages: list[str] = []


class MessageSentiment(BaseModel):
    text: str
    label: str  # negative, neutral, positive
    score: float
    weight: int


class AnalyzeResponse(BaseModel):
    messages: list[MessageSentiment]
    overall: str  # negative, neutral, positive
    satisfaction: int  # 1-5 (customer satisfaction score)
    weighted_score: float
    latency_ms: int


def normalize_conversation(messages: list[dict]) -> list[dict]:
    """Newest usable window (max 20) whose last message is the customer target."""
    cleaned = []
    for message in messages:
        content = str(message.get("content") or "").strip()
        if content:
            cleaned.append({"role": message["role"], "content": content})
    while cleaned and cleaned[-1]["role"] != "customer":
        cleaned.pop()
    return cleaned[-MAX_MESSAGES:]


def overall_from_score(score: int) -> str:
    if score <= 2:
        return "negative"
    if score >= 4:
        return "positive"
    return "neutral"


def score_conversation(conversation: list[dict]) -> tuple[int, list[float]]:
    encoded = encode_conversation(conversation)
    with _inference_slots, torch.inference_mode():
        logits = model(
            input_ids=torch.tensor([encoded["input_ids"]]),
            attention_mask=torch.tensor([encoded["attention_mask"]]),
        ).logits[0]
    probabilities = [float(p) for p in torch.softmax(logits.float(), dim=-1)]
    return int(torch.argmax(logits)) + 1, probabilities


@app.get("/health")
def health():
    """Health check endpoint - verifies model is loaded and working"""
    try:
        start = time.time()
        score_conversation([{"role": "customer", "content": "test"}])
        latency = int((time.time() - start) * 1000)
        return {
            "status": "ok",
            "model": "contextual-csat-v2",
            "model_loaded": True,
            "test_latency_ms": latency
        }
    except Exception as e:
        return {
            "status": "error",
            "model_loaded": False,
            "error": str(e)
        }


@app.post("/analyze", response_model=AnalyzeResponse)
def analyze(request: AnalyzeRequest):
    """
    Score the customer's satisfaction at their latest message.

    `conversation` carries customer/agent turns in order, ending with the
    message to score; up to 20 turns are used as context. Without it, `messages`
    are treated as the customer's own messages and the last one is scored.
    """
    start = time.time()

    if request.conversation:
        raw = [m.model_dump() for m in request.conversation]
    else:
        raw = [{"role": "customer", "content": text} for text in request.messages]
    conversation = normalize_conversation(raw)
    if not conversation:
        raise HTTPException(status_code=400, detail="conversation must end with a non-empty customer message")

    try:
        csat, probabilities = score_conversation(conversation)
    except ContractError as error:
        raise HTTPException(status_code=400, detail=str(error)) from error

    overall = overall_from_score(csat)
    # Expected score on the -1..1 axis (3 -> 0) so a fixed alert threshold keeps its meaning
    expected = sum((index + 1) * p for index, p in enumerate(probabilities))
    weighted_avg = max(-1.0, min(1.0, (expected - 3.0) / 2.0))
    latency = int((time.time() - start) * 1000)

    return AnalyzeResponse(
        messages=[MessageSentiment(
            text=conversation[-1]["content"][:100],
            label=overall,
            score=round(max(probabilities), 3),
            weight=1
        )],
        overall=overall,
        satisfaction=csat,
        weighted_score=round(weighted_avg, 3),
        latency_ms=latency
    )


if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8100)
