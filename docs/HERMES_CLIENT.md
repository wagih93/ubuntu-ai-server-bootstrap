# Hermes Client

Run Hermes on the remote PC, not on the GPU host. It connects to the selected
server as a custom OpenAI-compatible provider.

## Client configuration

In Hermes `config.yaml`, use the tailnet address and the Qwen4 model identifier
returned by `/v1/models`:

```yaml
providers:
  ai-host:
    api: http://AI-HOST-TAILNET:8080/v1
    key_env: AI_HOST_API_KEY
    transport: chat_completions
    default_model: qwen4-35b-a3b-custom-unbound-v1-4-compact
    context_length: 65536

model:
  default: qwen4-35b-a3b-custom-unbound-v1-4-compact
  provider: ai-host

compression:
  enabled: true
  threshold_tokens: 50000
```

Store the key only in Hermes' local environment file:

```dotenv
AI_HOST_API_KEY=<manual-local-secret>
```

Do not commit the populated Hermes `.env` or `config.yaml` if it contains a key.

## Safety

- Use `approvals.mode: smart` or `manual`.
- Do not use a persistent unattended or YOLO agent profile on a trusted machine.
- Keep Hermes tool access bounded to reviewed directories and commands.
- Access the AI host only over Tailscale/WireGuard or another trusted private
  network. Plain HTTP is acceptable only inside that encrypted tunnel; do not
  forward the port through a router.
- Use at least a 64K model context because Hermes system/tool definitions can be
  large. Enable context compression.

## Readiness checks

Run from the Hermes PC. Build a protected temporary curl header file so the
token is not exposed in the process argument list:

```bash
header_file="$(mktemp)"
chmod 600 "$header_file"
printf 'Authorization: Bearer %s\n' "$AI_HOST_API_KEY" >"$header_file"

curl -fsS -H "@$header_file" \
  "$HERMES_BASE_URL/models"

curl -fsS -H "@$header_file" \
  -H 'Content-Type: application/json' \
  "$HERMES_BASE_URL/chat/completions" \
  -d '{"model":"qwen4-35b-a3b-custom-unbound-v1-4-compact","messages":[{"role":"user","content":"Reply OK"}],"max_tokens":8}'

rm -f "$header_file"
```

Stop if either request is reachable from an untrusted network, works without the
expected key, or returns a different model than expected.
