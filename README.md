# OpenClaw Voice to Text Skill

A custom OpenClaw skill for speech-to-text using Alibaba Cloud Bailian ASR.

## Features

- Chinese-first STT flow with Bailian models
- Supports both:
  - short audio (`qwen3-asr-flash`)
  - long audio URL async transcription (`qwen3-asr-flash-filetrans`)
- Accepts audio URL or local audio file
- Optional transcript and raw JSON output save

## Requirements

- `bash`
- `curl`
- `python3`
- Bailian API key in environment:

```bash
export DASHSCOPE_API_KEY="sk-xxx"
```

## Usage

### Short audio (default model)

```bash
./scripts/transcribe.sh --audio-file ./demo.ogg --language zh
```

### URL input

```bash
./scripts/transcribe.sh --audio-url "https://example.com/audio.mp3" --language zh
```

### Long audio URL (async)

```bash
./scripts/transcribe.sh \
  --audio-url "https://example.com/meeting.mp3" \
  --model qwen3-asr-flash-filetrans \
  --poll-timeout 900
```

### Save outputs

```bash
./scripts/transcribe.sh \
  --audio-file ./demo.ogg \
  --save-text ./out.txt \
  --save-json ./out.json
```

## Region and Endpoint

- Region switch: `--region cn|intl|us`
- Or set custom base URL directly: `--base-url`

## Install as OpenClaw Skill

After publishing this repo:

```bash
npx skills add <owner>/openclaw-voice-to-text-skill -g --agent openclaw -y
```

## Notes

- `qwen3-asr-flash-filetrans` requires public URL input.
- For local files, default short-audio flow is recommended.
- See `references/troubleshooting.md` for common issues.

## License

MIT
