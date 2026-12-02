# ADR 0015: Two speech helpers: one downloads the Parakeet model, one runs it

- **Status:** Proposed
- **Date:** 2026-12-01
- **Enforced by:** the `VolantModelHost` and `VolantSpeechHost` entitlements in `project.yml`, checked on every release build by `Scripts/release.sh`; `VolantModelHostProtocol` and `VolantSpeechHostProtocol` in `Core/Sources/VolantCore/Dictation/SpeechModel.swift`; `SpeechModelTests`

## Context

Parakeet dictation needs a 632 MB Core ML model that Volant does not ship, and FluidAudio to run it. [ADR 0002](0002-sandboxed-app-with-capability-helpers.md) keeps the main app without a network entitlement, so the app cannot download the model, and `VolantFetchHost` is built for small extension and catalog files under a 512 KB cap. The first build linked FluidAudio into the app and into a download helper: it worked, but FluidAudio carries NVIDIA's NeMo text-processing library whether or not it is used, and Volant's zipped Release grew from 16 MB to 39 MB. Running the model in a helper puts dictation audio on an XPC connection, two short passes a second while listening; a helper that both runs the model and has network access would hold the owner's audio in a process that can send it anywhere.

## Decision

Two sandboxed XPC helpers, each with one job:

- `VolantModelHost` has `network.client` and the `REMBT6JY4N.com.mysticcoders.volant` app group. Its API is start, status and cancel for one download: the files in `ParakeetModelManifest`, pinned to one revision of FluidInference's Hugging Face repository with each file's size and SHA-256, fetched with URLSession, redirected only to `huggingface.co` or `*.hf.co` over HTTPS, kept only when size and hash match, with a completion marker written last into `Models/parakeet-ultra`, which is excluded from backups. It does not link FluidAudio.
- `VolantSpeechHost` has the app group and **no network**. It is the only process that links FluidAudio. It loads the model only from that folder and only when the marker is complete, and transcribes 16 kHz float samples the app sends, from one second up to ten minutes, replying with text and word timings.

The app links neither FluidAudio nor anything that downloads. It starts the download only when the owner presses Download in Settings, sends dictation audio to the speech helper while Parakeet is in use, and removes the model itself.

## Consequences

- Audio reaches only a process without network access, and the process with network access never sees audio or chooses what it fetches; the model on disk is byte for byte the reviewed revision.
- The zipped Release is about 29 MB instead of 39 MB; the remaining growth is FluidAudio, NeMo included, in the speech helper. Two more helpers must be built, signed and notarized.
- A new model version is a new manifest shipped in an update; the owner cannot point Volant at another model or revision.
- The speech helper compiles the model on its first load after each launch of the helper (several seconds) and holds it in memory while the app's connection is open; the app closes the connection when the owner switches back to Apple's engine or removes the model.
- Design and measurements: [Parakeet dictation](../dictation-parakeet.md).
