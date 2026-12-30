# Thompsons Personal AI

Two separate builds from this branch:

- **Thompsons AI** (`com.thompsons.personalai`): standalone app and App Shortcut.
- **Thompsons OS AI** (`com.thompsons.os`): the tested Linux edition with a draggable orb inside its unlocked desktop. The prior Windows and Linux builds/branches are not changed.

Both share the same native Swift implementation. The default model uses Apple's **on-device** Foundation Models API on iOS 26+ with Apple Intelligence enabled, not ChatGPT or Claude's servers. No API key, paid model, message-count quota or daily allowance is implemented. The device's finite context, capabilities, safety behavior, memory, supported language and iOS permissions still apply. Chat history stays in local application support; each app's container is independent. Recent excerpts only are used in the model prompt. No uploaded transcripts, automated network requests or account sign-in. The Search Web button explicitly opens the system browser; the assistant itself doesn't read the search results. Speech recognition requires support for on-device recognition and asks for microphone access. Notes and local reminders are proposed by actual model tool calls, and the app executes only after user approval. Saved notes, calculation, current local time, text-file reference, local speech output and a cancel button are implemented. A second downloadable open model is a future milestone; Claude is not bundled or represented as free unlimited.

Install the unsigned IPA through the user's existing FlekDeck signing workflow; test both on iPhone. Test offline with Apple Intelligence enabled, a basic question, calculator test, create/search a note, and a one-minute reminder (confirm). Test the floating orb in Thompsons OS, including lock/background behavior, and check existing Linux Apps. In Shortcuts, select the app's Open AI shortcut or create an Open App shortcut for the Action Button. iOS normal apps cannot overlay interactive controls over unrelated apps. The standalone and embedded builds have separate private local storage.

Build with Xcode 27 using the workflow; icon generated from source without a network download. The integrated LinuxRunner build retains its original GPL-3.0 source and notices. On-device model weights are supplied by iOS, not redistributed.
