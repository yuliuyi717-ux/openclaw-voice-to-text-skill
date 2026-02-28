#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  transcribe.sh (--audio-url URL | --audio-file PATH) [options]

Options:
  --model MODEL               Default: qwen3-asr-flash
                              (qwen3-asr-flash for short audio,
                               qwen3-asr-flash-filetrans for long URL audio)
  --region REGION             cn|intl|us (default: cn)
  --base-url URL              Override API base URL
  --language LANG             Optional language hint, e.g. zh
  --enable-itn                Enable inverse text normalization
  --disable-itn               Disable inverse text normalization (default)
  --save-json PATH            Save raw JSON response to PATH
  --save-text PATH            Save extracted text to PATH
  --poll-seconds N            Poll interval for async filetrans mode (default: 2)
  --poll-timeout N            Poll timeout seconds for async filetrans mode (default: 300)
  -h, --help                  Show this help message

Environment:
  DASHSCOPE_API_KEY           Required

Examples:
  transcribe.sh --audio-url https://example.com/voice.mp3
  transcribe.sh --audio-file ./voice.m4a --language zh --save-text ./out.txt
  transcribe.sh --audio-url https://example.com/meeting.mp3 --model qwen3-asr-flash-filetrans
EOF
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || {
    echo "Missing required command: $1" >&2
    exit 1
  }
}

extract_text() {
  python3 - <<'PY' "$1"
import json
import sys

raw = sys.argv[1]
text_parts = []

try:
    obj = json.loads(raw)
except Exception:
    print(raw)
    raise SystemExit(0)

if isinstance(obj, dict):
    transcripts = obj.get("transcripts")
    if isinstance(transcripts, list):
        for item in transcripts:
            if isinstance(item, dict):
                t = item.get("text")
                if isinstance(t, str) and t.strip():
                    text_parts.append(t.strip())

    output = obj.get("output")
    if isinstance(output, dict):
        choices = output.get("choices")
        if isinstance(choices, list) and choices:
            first = choices[0]
            if isinstance(first, dict):
                msg = first.get("message")
                if isinstance(msg, dict):
                    content = msg.get("content")
                    if isinstance(content, list):
                        for c in content:
                            if isinstance(c, dict):
                                t = c.get("text")
                                if isinstance(t, str) and t.strip():
                                    text_parts.append(t.strip())
                    elif isinstance(content, str) and content.strip():
                        text_parts.append(content.strip())

if not text_parts and isinstance(obj, dict):
    t = obj.get("text")
    if isinstance(t, str) and t.strip():
        text_parts.append(t.strip())

if text_parts:
    print("\n".join(text_parts))
else:
    print(raw)
PY
}

get_base_url() {
  local region="$1"
  case "$region" in
    cn) echo "https://dashscope.aliyuncs.com" ;;
    intl) echo "https://dashscope-intl.aliyuncs.com" ;;
    us) echo "https://dashscope-us.aliyuncs.com" ;;
    *)
      echo "Unsupported region: $region (expected cn|intl|us)" >&2
      exit 1
      ;;
  esac
}

AUDIO_URL=""
AUDIO_FILE=""
MODEL="qwen3-asr-flash"
REGION="cn"
BASE_URL=""
LANGUAGE=""
ENABLE_ITN="false"
SAVE_JSON=""
SAVE_TEXT=""
POLL_SECONDS="2"
POLL_TIMEOUT="300"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --audio-url)
      AUDIO_URL="${2:-}"
      shift 2
      ;;
    --audio-file)
      AUDIO_FILE="${2:-}"
      shift 2
      ;;
    --model)
      MODEL="${2:-}"
      shift 2
      ;;
    --region)
      REGION="${2:-}"
      shift 2
      ;;
    --base-url)
      BASE_URL="${2:-}"
      shift 2
      ;;
    --language)
      LANGUAGE="${2:-}"
      shift 2
      ;;
    --enable-itn)
      ENABLE_ITN="true"
      shift
      ;;
    --disable-itn)
      ENABLE_ITN="false"
      shift
      ;;
    --save-json)
      SAVE_JSON="${2:-}"
      shift 2
      ;;
    --save-text)
      SAVE_TEXT="${2:-}"
      shift 2
      ;;
    --poll-seconds)
      POLL_SECONDS="${2:-}"
      shift 2
      ;;
    --poll-timeout)
      POLL_TIMEOUT="${2:-}"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "$AUDIO_URL" && -z "$AUDIO_FILE" ]]; then
  echo "You must provide --audio-url or --audio-file" >&2
  usage >&2
  exit 1
fi

if [[ -n "$AUDIO_URL" && -n "$AUDIO_FILE" ]]; then
  echo "Use only one input source: --audio-url or --audio-file" >&2
  exit 1
fi

if [[ -z "${DASHSCOPE_API_KEY:-}" ]]; then
  echo "Missing DASHSCOPE_API_KEY. Export your Bailian API key first." >&2
  exit 1
fi

require_cmd curl
require_cmd python3

if [[ -n "$AUDIO_FILE" && ! -f "$AUDIO_FILE" ]]; then
  echo "Audio file not found: $AUDIO_FILE" >&2
  exit 1
fi

if [[ -z "$BASE_URL" ]]; then
  BASE_URL=$(get_base_url "$REGION")
fi
BASE_URL="${BASE_URL%/}"

RAW_OUTPUT=""

if [[ "$MODEL" == *"filetrans"* ]]; then
  if [[ -z "$AUDIO_URL" ]]; then
    echo "Model $MODEL requires --audio-url (publicly reachable URL)." >&2
    exit 1
  fi

  SUBMIT_PAYLOAD=$(python3 - <<'PY' "$MODEL" "$AUDIO_URL" "$ENABLE_ITN" "$LANGUAGE"
import json
import sys

model, audio_url, enable_itn, language = sys.argv[1:]
payload = {
    "model": model,
    "input": {"file_url": audio_url},
    "parameters": {
        "channel_id": [0],
        "enable_itn": enable_itn == "true",
        "enable_words": True,
    },
}
if language:
    payload["parameters"]["language"] = language
print(json.dumps(payload, ensure_ascii=True))
PY
)

  SUBMIT_RESPONSE=$(curl -sS -X POST "$BASE_URL/api/v1/services/audio/asr/transcription" \
    -H "Authorization: Bearer $DASHSCOPE_API_KEY" \
    -H "Content-Type: application/json" \
    -H "X-DashScope-Async: enable" \
    -w "\n%{http_code}" \
    --data "$SUBMIT_PAYLOAD")

  SUBMIT_BODY=${SUBMIT_RESPONSE%$'\n'*}
  SUBMIT_CODE=${SUBMIT_RESPONSE##*$'\n'}

  if [[ "$SUBMIT_CODE" -lt 200 || "$SUBMIT_CODE" -ge 300 ]]; then
    echo "Bailian submit failed (HTTP $SUBMIT_CODE)." >&2
    echo "$SUBMIT_BODY" >&2
    exit 1
  fi

  TASK_ID=$(python3 - <<'PY' "$SUBMIT_BODY"
import json
import sys
try:
    obj = json.loads(sys.argv[1])
except Exception:
    print("")
    raise SystemExit(0)
print((obj.get("output") or {}).get("task_id", ""))
PY
)

  if [[ -z "$TASK_ID" ]]; then
    echo "Bailian submit succeeded but no task_id returned." >&2
    echo "$SUBMIT_BODY" >&2
    exit 1
  fi

  START_TS=$(date +%s)
  FINAL_BODY=""

  while true; do
    QUERY_RESPONSE=$(curl -sS -X GET "$BASE_URL/api/v1/tasks/$TASK_ID" \
      -H "Authorization: Bearer $DASHSCOPE_API_KEY" \
      -H "Content-Type: application/json" \
      -H "X-DashScope-Async: enable" \
      -w "\n%{http_code}")

    QUERY_BODY=${QUERY_RESPONSE%$'\n'*}
    QUERY_CODE=${QUERY_RESPONSE##*$'\n'}

    if [[ "$QUERY_CODE" -lt 200 || "$QUERY_CODE" -ge 300 ]]; then
      echo "Bailian task query failed (HTTP $QUERY_CODE)." >&2
      echo "$QUERY_BODY" >&2
      exit 1
    fi

    TASK_STATUS=$(python3 - <<'PY' "$QUERY_BODY"
import json
import sys
try:
    obj = json.loads(sys.argv[1])
except Exception:
    print("")
    raise SystemExit(0)
print((obj.get("output") or {}).get("task_status", ""))
PY
)

    case "$TASK_STATUS" in
      SUCCEEDED)
        FINAL_BODY="$QUERY_BODY"
        break
        ;;
      FAILED|UNKNOWN)
        echo "Bailian transcription task ended with status: $TASK_STATUS" >&2
        echo "$QUERY_BODY" >&2
        exit 1
        ;;
      *)
        NOW_TS=$(date +%s)
        if (( NOW_TS - START_TS > POLL_TIMEOUT )); then
          echo "Single request timeout while polling Bailian task (task_id=$TASK_ID)." >&2
          echo "$QUERY_BODY" >&2
          exit 1
        fi
        sleep "$POLL_SECONDS"
        ;;
    esac
  done

  TRANSCRIPTION_URL=$(python3 - <<'PY' "$FINAL_BODY"
import json
import sys
try:
    obj = json.loads(sys.argv[1])
except Exception:
    print("")
    raise SystemExit(0)
out = obj.get("output") or {}
res = out.get("result")
if isinstance(res, dict) and isinstance(res.get("transcription_url"), str):
    print(res.get("transcription_url"))
    raise SystemExit(0)
results = out.get("results")
if isinstance(results, list) and results:
    first = results[0]
    if isinstance(first, dict) and isinstance(first.get("transcription_url"), str):
        print(first.get("transcription_url"))
        raise SystemExit(0)
print("")
PY
)

  if [[ -n "$TRANSCRIPTION_URL" ]]; then
    RAW_OUTPUT=$(curl -sS "$TRANSCRIPTION_URL")
  else
    RAW_OUTPUT="$FINAL_BODY"
  fi
else
  AUDIO_INPUT="$AUDIO_URL"

  if [[ -n "$AUDIO_FILE" ]]; then
    FILE_BYTES=$(wc -c < "$AUDIO_FILE" | tr -d '[:space:]')
    if [[ "$MODEL" == "qwen3-asr-flash" && "$FILE_BYTES" -gt 10485760 ]]; then
      echo "Local file is larger than 10MB, which exceeds qwen3-asr-flash local input limit." >&2
      echo "Use --audio-url with qwen3-asr-flash-filetrans for long files." >&2
      exit 1
    fi

    AUDIO_INPUT=$(python3 - <<'PY' "$AUDIO_FILE"
import base64
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
suffix = path.suffix.lower()
mime = {
    ".mp3": "audio/mpeg",
    ".m4a": "audio/mp4",
    ".wav": "audio/wav",
    ".aac": "audio/aac",
    ".ogg": "audio/ogg",
    ".opus": "audio/opus",
    ".flac": "audio/flac",
    ".amr": "audio/amr",
}.get(suffix, "application/octet-stream")
encoded = base64.b64encode(path.read_bytes()).decode("ascii")
print(f"data:{mime};base64,{encoded}")
PY
)
  fi

  SYNC_PAYLOAD=$(python3 - <<'PY' "$MODEL" "$AUDIO_INPUT" "$ENABLE_ITN" "$LANGUAGE"
import json
import sys

model, audio_input, enable_itn, language = sys.argv[1:]
asr_options = {"enable_itn": enable_itn == "true"}
if language:
    asr_options["language"] = language
payload = {
    "model": model,
    "input": {
        "messages": [
            {"role": "system", "content": [{"text": ""}]},
            {"role": "user", "content": [{"audio": audio_input}]},
        ]
    },
    "parameters": {"asr_options": asr_options},
}
print(json.dumps(payload, ensure_ascii=True))
PY
)

  SYNC_RESPONSE=$(curl -sS -X POST "$BASE_URL/api/v1/services/aigc/multimodal-generation/generation" \
    -H "Authorization: Bearer $DASHSCOPE_API_KEY" \
    -H "Content-Type: application/json" \
    -w "\n%{http_code}" \
    --data "$SYNC_PAYLOAD")

  SYNC_BODY=${SYNC_RESPONSE%$'\n'*}
  SYNC_CODE=${SYNC_RESPONSE##*$'\n'}

  if [[ "$SYNC_CODE" -lt 200 || "$SYNC_CODE" -ge 300 ]]; then
    echo "Bailian transcription failed (HTTP $SYNC_CODE)." >&2
    echo "$SYNC_BODY" >&2
    exit 1
  fi

  RAW_OUTPUT="$SYNC_BODY"
fi

if [[ -n "$SAVE_JSON" ]]; then
  printf '%s\n' "$RAW_OUTPUT" > "$SAVE_JSON"
fi

if [[ -n "$SAVE_TEXT" ]]; then
  EXTRACTED_TEXT=$(extract_text "$RAW_OUTPUT")
  printf '%s\n' "$EXTRACTED_TEXT" > "$SAVE_TEXT"
fi

printf '%s\n' "$RAW_OUTPUT"
