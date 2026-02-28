---
name: openclaw-voice-to-text
description: Convert audio to text with Alibaba Cloud Bailian ASR models. Use when the user asks for speech-to-text, voice note transcription, meeting transcript generation, subtitle text extraction, or Chinese audio transcription.
---

# OpenClaw Voice To Text

Use this skill to run STT through Bailian (`DASHSCOPE_API_KEY`) from either a public audio URL or a local audio file.

## Quick workflow

1. Confirm `DASHSCOPE_API_KEY` is available.
2. Choose input type:
   - URL input: `--audio-url`
   - Local file input: `--audio-file`
3. Run the wrapper script.
4. Return transcript text, and optionally save raw JSON.

## Preconditions

- `DASHSCOPE_API_KEY` configured
- `curl` and `python3` available
- Reachable audio input (URL or local file)

If prerequisites are missing, report exactly what is missing and how to fix it.

## Run commands

Basic URL transcription (recommended default):

```bash
./scripts/transcribe.sh --audio-url "https://example.com/voice.mp3"
```

Basic local-file transcription (short audio):

```bash
./scripts/transcribe.sh --audio-file "./recordings/demo.m4a" --language zh
```

Long URL audio with async filetrans model:

```bash
./scripts/transcribe.sh \
  --audio-url "https://example.com/meeting-long.mp3" \
  --model qwen3-asr-flash-filetrans \
  --poll-timeout 900
```

Save both JSON and plain text:

```bash
./scripts/transcribe.sh \
  --audio-file "./recordings/demo.m4a" \
  --language zh \
  --save-json "./out/demo.json" \
  --save-text "./out/demo.txt"
```

## Model guidance

- `qwen3-asr-flash`:
  - Best for short audio
  - Supports URL + local file (as data URL)
- `qwen3-asr-flash-filetrans`:
  - Best for long audio
  - Requires public URL input (no local file direct upload)

## Output handling

- Default: print raw JSON response from Bailian
- `--save-text`: writes extracted transcript text
- `--save-json`: saves raw response for debugging/post-processing

## Failure behavior

- If command fails once, report it as a single-call timeout/failure, not full task interruption.
- Retry once when failure looks transient.
- For persistent failures, use `references/troubleshooting.md` and report next action.

## Resources

- Script: `scripts/transcribe.sh`
- Troubleshooting: `references/troubleshooting.md`
