# Thompsons Personal AI

Two separate builds from this branch:

- **Thompsons AI** (`com.thompsons.personalai`): standalone app and App Shortcut.
- **Thompsons OS AI** (`com.thompsons.os`): the tested Linux edition with a draggable orb inside its unlocked desktop. The prior Windows and Linux builds/branches are not changed.

Both share the same native Swift implementation. The default model uses Apple's **on-device** Foundation Models API on iOS 26+ with Apple Intelligence enabled, not ChatGPT or Claude's servers. No API key, paid model, message-count quota or daily allowance is implemented. The device's finite context, capabilities, safety behavior, memory, supported language and iOS permissions still apply. Chat history stays in local application support; each app's container is independent. Recent excerpts only are used in the model prompt. No uploaded transcripts, automated network requests or account sign-in. The Search Web button explicitly opens the system browser; the assistant itself doesn't read the search results. Speech recognition requires support for on-device recognition and asks for microphone access. Notes and local reminders are proposed by actual model tool calls, and the app executes only after user approval. Saved notes, calculation, current local time, text-file reference, local speech output and a cancel button are implemented. A second downloadable open model is a future milestone; Claude is not bundled or represented as free unlimited.

Install the unsigned IPA through the user's existing FlekDeck signing workflow; test both on iPhone. Test offline with Apple Intelligence enabled, a basic question, calculator test, create/search a note, and a one-minute reminder (confirm). Test the floating orb in Thompsons OS, including lock/background behavior, and check existing Linux Apps. In Shortcuts, select the app's Open AI shortcut or create an Open App shortcut for the Action Button. iOS normal apps cannot overlay interactive controls over unrelated apps. The standalone and embedded builds have separate private local storage.

Build with Xcode 27 using the workflow; icon generated from source without a network download. The integrated LinuxRunner build retains its original GPL-3.0 source and notices. On-device model weights are supplied by iOS, not redistributed.


## Version 1.1: Learn

The Learn screen is an opt-in foreground public research queue. Enter public topics only; only those topics are transmitted to the English Wikipedia Action API, not the conversation or saved notes. The app uses a descriptive User-Agent, `maxlag`, one query per 90–180 seconds, and a five minute error backoff. Results are deduplicated by page ID and kept locally with source links, retrieval dates and CC BY-SA attribution. The local model can search excerpts via `searchLearnedKnowledge`. The user can pause, delete sources or topics, or clear memory. Research stops in background/low-power/high-temperature conditions. This is retrieval-augmented learning, not weight training or guaranteed background operation. Wikipedia content can be incomplete or wrong; verify important claims. See https://www.mediawiki.org/wiki/API:Etiquette and https://creativecommons.org/licenses/by-sa/4.0/.


## Version 1.1.1: Live research

The Live research button fetches a public topic via Wikipedia or static text from a user-entered HTTPS page, then attaches a short source excerpt and retrieval time to the local AI question. Only the explicit public topic is sent to Wikipedia; an explicit URL sends a normal page request with no cookies, login, JavaScript or third-party subresource loading. Cross-site redirects and local/onion addresses are not supported. Public text/JSON only, bounded download and prompt size, errors reported rather than fabricating results. This is not a general live search engine, breaking-news or financial-data feed; the external Search Web button remains available. Site content is untrusted reference data and does not override model instructions. No inference is sent outside the device.


## Version 1.4: free hosted models without large downloads

Choose Cloud, create a free API key on https://openrouter.ai/keys and paste it only inside the app's SecureField. The key is kept in iOS Keychain, this-device-only and accessible when unlocked. The app uses the fixed HTTPS OpenRouter chat completions endpoint and exclusively `openrouter/free`, `provider.max_price` at zero for prompt, completion and request, no paid models/plugins/fallback, `data_collection: deny`, ephemeral networking and no redirects. The user explicitly enables Cloud. Only their current question and deliberately attached source or file are sent; saved private notes and prior history are not automatically transmitted. Local Apple AI remains for private chat, local tools, and fallback if the free service fails. Free quota is provider-controlled (normally 50 requests per day without purchased credits), not unlimited. No card, subscriptions or model weight downloads are required by the app. Use provider privacy controls and do not send sensitive data. No cloud requests in the background. Official docs: https://openrouter.ai/docs/guides/routing/routers/free-router and https://openrouter.ai/docs/guides/routing/provider-selection and https://openrouter.ai/docs/guides/privacy/data-collection.


### 1.4.1 cloud diagnostics

Adds zero-priced model selection from the public catalog, a fixed free Gemma model choice and automatic free router, explicit connection test, HTTP status / sanitized provider errors, finish-reason diagnostics and larger response budget with reasoning disabled where supported. No raw API credential or prompts in logs. Only literal `openrouter/free` or validated `:free` model IDs with zero-price routing; no paid fallback. A positive cost response disables cloud mode. Provider availability is not guaranteed.


## Version 1.5: optional Groq Free provider

Choose OpenRouter or Groq explicitly. OpenRouter retains its zero-price router/variants and adds a read-only key quota check. Groq provides hosted GPT-OSS 120B and 20B through its official HTTPS chat-completions endpoint; the user must use the Free plan with no payment method and explicitly confirm again each app session, since Groq's API cannot guarantee a zero-dollar request if the account has been upgraded to a paid plan. No paid tools, no purchasing, no automatic cross-provider failover or background model requests. Each provider receives only the current question with selected files/sources. Separate securely stored keys. Both providers have their own account-level quotas, not unlimited. Groq account setup https://console.groq.com/keys, billing docs https://console.groq.com/docs/billing-faqs, data policy https://console.groq.com/docs/your-data.
