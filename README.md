# Hermes Agent — install verification (macOS / Linux)

A small, **read-only** check you can run after installing [Hermes Agent](https://hermes-agent.nousresearch.com/docs).

It does not install packages, stop services, or print secret values. It collects the facts you need to tell whether an install is actually working: Hermes is on `PATH`, `hermes doctor` runs, config is readable, provider variable **names** exist. A real chat smoke test is a separate manual step in `checklist.md` (step 10) — the script does not run a chat.

## Files

| File | Purpose |
|---|---|
| `hermes_check.sh` | Read-only diagnostic script. Human-readable output or `--json`. |
| `checklist.md` | Ten-step manual check with explicit PASS/FAIL conditions. |

## Quick start

```bash
git clone https://github.com/KhanhPhQ/hermes-agent-verify.git
cd hermes-agent-verify

# Human-readable
bash hermes_check.sh

# Machine-readable
bash hermes_check.sh --json
```

The script prints **names** of provider variables, never their values. It reads `~/.hermes/.env` only; if you use per-profile `.env` files, checklist step 8 checks those manually and `hermes doctor` validates the active profile. Output includes local paths; redact them before sharing publicly.

## What PASS means

A PASS confirms that, on this machine at this moment:

- `hermes` is found in a fresh shell and reports a version;
- `hermes doctor` exits without blocking errors;
- `hermes doctor` reports config and provider names correctly;
- a real `hermes chat -q "..."` turn returns the expected line — this is a manual step in `checklist.md` (step 10); the script does not run it.

It does **not** prove that every custom tool, chat channel, scheduled job, or third-party account works. It also does not cover Windows outside WSL. See `checklist.md` for the exact boundaries.

## Need it done for you?

I offer a paid remote setup + written verification report:

- [Fiverr — Hermes Agent install & verify](https://www.fiverr.com/khanh_phq/install-hermes-or-openclaw-on-your-machine-and-verify-it)
- [Freelancer — install and verify Hermes Agent](https://www.freelancer.com/service/hermes_agent/i-will-install-hermes-agent-on-mac-linux-vps)

You keep control of your accounts and keys. I never ask for passwords or API keys in chat.

## License

MIT — see `LICENSE`.
