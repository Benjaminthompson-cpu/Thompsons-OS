# Thompsons OS AI Agent backend

This folder contains a Cloudflare Worker that connects the iPhone app to **Cloudflare Workers AI**. The app sends a message to the Worker using a separate private bearer token. No OpenAI API key is needed for this setup.

## Cloudflare setup (free-tier configuration)

1. In the Cloudflare dashboard, open **Workers & Pages** and select your Worker.
2. Open **Settings → Bindings** and add a **Workers AI** binding.
3. Set the binding variable name to exactly `AI`, then save it.
4. Open **Settings → Variables and Secrets** and add `APP_BEARER_TOKEN` as a secret. Use a randomly generated private token of at least 32 characters. Do not use an API key or paste the token into GitHub.
5. Open **Edit code**, replace the editor contents with the complete `cloudflare-worker.js` file from this folder, then choose **Save and Deploy**.

The Worker uses the model `@cf/google/gemma-4-26b-a4b-it`. Workers AI has a free daily allocation on the Cloudflare Workers Free plan. Requests can fail after the free daily allocation is used; do not upgrade the plan or enable paid usage if you want to keep this setup free. Check Cloudflare's current Workers AI pricing and model availability before making configuration changes.

## Connect Thompsons OS

1. Open **AI Agent** in Thompsons OS.
2. In **Private Backend**, enter your Worker HTTPS URL, for example `https://your-worker.your-subdomain.workers.dev`.
3. Enter the same `APP_BEARER_TOKEN` value in **Private app access token**.
4. Tap **Save connection securely**. The app stores this app token in the iPhone Keychain.
5. Test the connection by sending a short message.

You can check the backend without sending a chat message by opening `https://your-worker.your-subdomain.workers.dev/health`. A healthy response should show `ok: true`, `appBearerTokenConfigured: true`, and `workersAIBindingConfigured: true`.

## Capabilities and limitations

- This version provides AI chat through Cloudflare Workers AI.
- Live web search and automatic source citations are not included in this version. The assistant is instructed not to pretend it has verified live information.
- The Worker accepts a JSON request containing a `message` string and returns a JSON response containing `reply`.
- The Worker authenticates requests using the private `APP_BEARER_TOKEN`. Never put this token in the public repository, an issue, or a chat.
- The token is intended for your own app/device; this is not a full multi-user identity system.
- For films, television, and live streams, the assistant should point to legitimate services and must not help bypass DRM, subscriptions, or regional restrictions.

## Deployment

The GitHub Actions deployment workflow requires Cloudflare deployment credentials and a working GitHub Actions runner. If that workflow cannot obtain a runner, deploy manually from the Cloudflare dashboard using **Edit code → Save and Deploy**.
