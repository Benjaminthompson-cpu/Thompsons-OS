# Thompsons OS AI Agent backend

This folder contains a Cloudflare Worker that keeps the OpenAI API key on the server. The iPhone app sends requests to the Worker using a separate private bearer token. Neither secret belongs in the iOS source code or IPA.

## Deploy from a phone

1. Sign in to the Cloudflare dashboard and open **Workers & Pages**.
2. Create a Worker named `thompsons-os-ai`.
3. Open the Worker editor and replace its starter code with the complete contents of `cloudflare-worker.js` from this folder in the GitHub repository.
4. Deploy the Worker. Copy its HTTPS address, which will look like `https://thompsons-os-ai.<your-subdomain>.workers.dev`.
5. Open the Worker **Settings → Variables and Secrets** and add two secrets (not plain-text variables):
   - `OPENAI_API_KEY` — your OpenAI project API key.
   - `APP_BEARER_TOKEN` — a new, randomly generated private password/token of at least 32 characters. Generate and keep it in a password manager. Do not use your OpenAI key for this.
6. Save the secrets and redeploy if the dashboard asks.

## Connect Thompsons OS

1. Open **AI Agent** in Thompsons OS.
2. In **Private Backend**, paste the Worker HTTPS address into the URL field.
3. Paste the value of `APP_BEARER_TOKEN` into **Private app access token**.
4. Tap **Save connection securely**. The app stores this app token in the iPhone Keychain. It does not store your OpenAI API key.
5. Ask a question. Current-information requests can use OpenAI's hosted web search and the response includes source links when supplied by the API.

## Security and cost

- Never paste the OpenAI API key into the app, a chat, an issue, or a Git commit.
- Keep the Worker app token private. Anyone with it can use your Worker and incur API usage.
- Use a dedicated OpenAI project key, set a spend limit/usage alerts, and rotate the key if it is exposed.
- API usage is billed by OpenAI. Cloudflare Worker hosting may have free-tier limits; check the current dashboard plan and usage.
- This starter Worker authenticates requests but is not a full multi-user identity system. It is intended for your own app/device and private token.
- Web research is limited to publicly accessible pages and the model's web-search tool. It does not bypass paywalls, DRM, subscriptions, or regional restrictions. Streaming suggestions should point to legitimate services.
