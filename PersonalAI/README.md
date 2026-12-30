# Thompsons Personal AI

Two separate builds from this branch:

- **Thompsons AI** (`com.thompsons.personalai`): standalone app and App Shortcut.
- **Thompsons OS AI** (`com.thompsons.os`): the tested Linux edition with a draggable orb inside its unlocked desktop. The prior Windows and Linux builds/branches are not changed.

Both share the same native Swift implementation. The default model uses Apple's **on-device** Foundation Models API on iOS 26+ with Apple Intelligence enabled, not ChatGPT or Claude's servers. No API key, paid model, message-count quota or daily allowance is implemented. The device's finite context, capabilities, safety behavior, memory, supported language and iOS permissions still apply. Chat history stays in local application support; each app's container is independent. Recent excerpts only are used in the model prompt. No uploaded transcripts, automated network requests or account sign-in. The Search Web button explicitly opens the system browser; the assistant itself doesn't read the search results. Speech recognition requires support for on-device recognition and asks for microphone access. Notes and local reminders are proposed by actual model tool calls, and the app executes only after user approval. Saved notes, calculation, current local time, text-file reference, local speech output and a cancel button are implemented. A second downloadable open model is a future milestone; Claude is not bundled or represented as free unlimited.

Install the unsigned IPA through the user's existing FlekDeck signing workflow; test both on iPhone. Test offline with Apple Intelligence enabled, a basic question, calculator test, create/search a note, and a one-minute reminder (confirm). Test the floating orb in Thompsons OS, including lock/background behavior, and check existing Linux Apps. In Shortcuts, select the app's Open AI shortcut or create an Open App shortcut for the Action Button. iOS normal apps cannot overlay interactive controls over unrelated apps. The standalone and embedded builds have separate private local storage.

Build with Xcode 27 using the workflow; icon generated from source without a network download. The integrated LinuxRunner build retains its original GPL-3.0 source and notices. On-device model weights are supplied by iOS, not redistributed.


## Version 1.1: Learn

The Learn screen is an opt-in foreground public research queue. Enter public topics only; only those topics are transmitted to the English Wikipedia Action API, not the conversation or saved notes. The app uses a descriptive User-Agent, `maxlag`, one query per 90–180 seconds, and a five minute error backoff. Results are deduplicated by page ID and kept locally with source links, retrieval dates and CC BY-SA attribution. The local model can search excerpts via `searchLearnedKnowledge`. The user can pause, delete sources or topics, or clear memory. Research stops in background/low-power/high-temperature conditions. This is retrieval-augmented learning, not weight training or guaranteed background operation. Wikipedia content can be incomplete or wrong; verify important claims. See https://www.mediawiki.org/wiki/API:Etiquette and https://creativecommons.org/licenses/by-sa/4.0/.


## Version 1.2 experimental model runtime

On iOS 27, use Models to switch between Apple local AI and MLX local inference. The app links MLX Swift LM 3.32.3, Swift Hugging Face 0.9.0, Swift Transformers 1.3.0. Choose a model explicitly to download its public weights, then prompt and generate locally. Qwen 3.5 2B, Qwen3 4B, Qwen3 8B quantized public MLX conversions are selected according to available process RAM and storage; 8B may not fit on iPhone. No cloud inference or model weights bundled. Use Wi-Fi. The Apple model remains the fallback. This experimental branch first validates the standalone build; the embedded integration follows after the device test. Upstream model cards: https://huggingface.co/mlx-community/Qwen3.5-2B-4bit, https://huggingface.co/mlx-community/Qwen3-4B-4bit, https://huggingface.co/mlx-community/Qwen3-8B-4bit. Third-party license files are included in compiled app and source artifact.


## Version 1.3: combined downloadable models and Live research


The Live research button fetches a public topic via Wikipedia or static text from a user-entered HTTPS page, then attaches a short source excerpt and retrieval time to the local AI question. Only the explicit public topic is sent to Wikipedia; an explicit URL sends a normal page request with no cookies, login, JavaScript or third-party subresource loading. Cross-site redirects and local/onion addresses are not supported. Public text/JSON only, bounded download and prompt size, errors reported rather than fabricating results. This is not a general live search engine, breaking-news or financial-data feed; the external Search Web button remains available. Site content is untrusted reference data and does not override model instructions. No inference is sent outside the device.
