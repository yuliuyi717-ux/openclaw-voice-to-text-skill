# Troubleshooting

## missing DASHSCOPE_API_KEY

Configure your Bailian API key:

```bash
export DASHSCOPE_API_KEY="sk-xxx"
```

## invalid or expired key

If response contains auth errors (`401`/`403`), confirm:

- Key is from the correct region (cn / intl / us)
- Key is not expired or revoked
- `DASHSCOPE_API_KEY` is exported in the current shell

## local file too large

`qwen3-asr-flash` local input is limited (short audio, <=10MB).

Use long-file async model with URL input instead:

```bash
./scripts/transcribe.sh --audio-url "https://.../audio.mp3" --model qwen3-asr-flash-filetrans
```

## filetrans mode rejects local files

`qwen3-asr-flash-filetrans` requires public URL input.

- Upload audio to OSS or another public object storage
- Ensure URL returns HTTP 200

## frequent timeout on long audio

- Use `qwen3-asr-flash-filetrans`
- Increase poll timeout, e.g. `--poll-timeout 900`
- Retry once with the same input

## language recognition is off

Set language explicitly:

```bash
--language zh
```
