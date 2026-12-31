# Parakeet dictation

Settings › Dictation › Speech engine offers **Parakeet** beside Apple's SpeechAnalyzer. Parakeet is Parakeet Ultra (NVIDIA's Parakeet TDT 0.6B v3, retrained by Moondream, CC BY 4.0) as FluidInference's Core ML build, the same model Volant for iPhone uses. It is off by default, per Mac (`dictationEngine`, never in `SettingsSync.keys`), and needs a one-time 632 MB download.

## How it works

- **Download.** Download in Settings opens `VolantModelHost`, which fetches the files in `ParakeetModelManifest` (20 files, one pinned revision of FluidInference's Hugging Face repository, each with its size and SHA-256) into `Models/parakeet-ultra` in the app group (the folder name FluidAudio loads Ultra from), excluded from backups. Redirects go only to Hugging Face and its CDN over HTTPS, a file is kept only when its size and hash match, and a marker naming the revision is written last ([ADR 0015](adr/0015-speech-model-download-helper.md)). Settings polls the helper twice a second for progress; Cancel keeps verified files, and the next download skips them. Remove closes the speech helper and deletes the folder. `ParakeetModelManifest.isComplete` (the marker and every file's size) decides whether the model is present.
- **Running.** `VolantSpeechHost`, which has no network access, is the only process that links FluidAudio. The app sends it 16 kHz float samples over XPC and gets back the text and word timings; it holds the loaded model while the app's connection is open.
- **Listening.** The microphone tap converts audio to 16 kHz mono and keeps it in the app's memory. Once a second of audio has arrived, a pass over the latest window runs every half second, and its reading, cleaned like every Apple phrase (fillers, vocabulary, close matches, spoken numbers and punctuation), replaces the live text (`LiveTranscriptWindow`). The speech helper loads the model while the owner starts speaking; its first load compiles the model for this Mac and takes several seconds, during which no live text appears.
- **Finishing.** After the 200 ms release tail, the live passes stop and one pass over the whole recording writes the finished text, which gets the same cleanup, the optional Apple Intelligence cleanup and list formatting. A dictation that stayed below the silence threshold is discarded unread, as with Apple's engine.
- **Typing.** Parakeet types or copies only that finished text. With Type at the cursor and Type while speaking both on, Parakeet types once when the owner finishes, and Settings says so under the Type picker.
- **macOS 15.** Parakeet needs neither SpeechAnalyzer nor macOS 26, so it is the one way to dictate on macOS 15. FluidAudio supports macOS 14 and later.

## Why these choices

Measured on an M4 Max under macOS 27.0.1 with eight real dictation recordings, cut to 10, 30 and 60 seconds, using a standalone harness that replays audio at real-time pace into each engine (December 1, 2026; Parakeet TDT 0.6B v3 through FluidAudio 0.15.6, the same architecture and size as Ultra):

| Approach | Word shown after it is spoken (median, p90) | Finished text after release |
| --- | --- | --- |
| Apple, `.volatileResults` only | 2.4 s, 3.6 s | 0.04–0.09 s |
| Apple, with `.fastResults` | 0.57 s, 0.96 s (30 s clips) | 0.02 s |
| Parakeet passes every 1 s (Hex's setting) | 0.6–0.75 s, 1.4 s | 0.14–0.48 s |
| **Parakeet passes every 0.5 s (this design)** | 0.42–0.53 s, 0.8–1.0 s | 0.14–0.39 s |
| Parakeet passes every 0.25 s | 0.27–0.38 s, 0.7–0.9 s | 0.14–0.47 s |
| One Parakeet pass after release, no live text | none until release | 0.08 s (10 s) to 1.0 s (60 s) |

- **Half-second passes** keep the Neural Engine busy 13–28% of the time while listening (model time per second of audio), against 25–48% at a quarter second, for a fifth of a second less lag.
- **No typing while speaking.** Hex's settle rule (words two passes agree on, short of the last two) keeps the largest count it ever settled, so after the 20-second window moves, words two passes disagree on stay "settled" and the text flips between readings ("that we can And can work" and "that we can can work" on alternate passes). With a stricter rule that types only agreed words and never retypes, a pass every second typed 2.9 s behind speech, with 96–99% of typed words matching a full pass and only 43–64% of the dictation typed before release; faster passes typed up to 15% wrong words. Typed text cannot be taken back, so Parakeet types once, from the full pass.
- **Freezing.** `LiveTranscriptWindow` freezes only words the latest two passes agree on, so the shown text does not flip; with token timings missing it never freezes and the window simply grows.
- **The full pass at release** matters for longer dictations: by 60 seconds, the live window's text matched a single full pass only 91–93% of the time.

Not measured: accuracy against hand-checked transcripts (the two engines' finished texts shared 87–90% of their words, which says nothing about which is right), the signed app with a live microphone, memory in the signed app, and slower Macs. Apple's own engine also runs on the Neural Engine in the `localspeechrecognition` service, so its live mode is not free either; it used 1–2% CPU there during a live run.

## Size

FluidAudio carries NVIDIA's NeMo text-processing library whether or not it is used. Linked into the app and a FluidAudio-based download helper, it took Volant's zipped Release from 16 MB to 39 MB; with FluidAudio only in the speech helper and a URLSession download helper, the zipped Release is about 29 MB (app binary unchanged at 19 MB, `VolantModelHost` 3.2 MB, `VolantSpeechHost` 25 MB, unsigned Release builds, December 1, 2026).

## Privacy

Audio and text stay in memory and are never logged or written. Audio reaches only the speech helper, which has no network access; the model helper, which has, takes no input from the app and never sees audio. The model folder is per Mac and not backed up.

## Checks

- `swift test --package-path Core --filter LiveTranscriptWindow`, `--filter SpeechModel` and `--filter testDictationEngine`.
- `SpeechDictationTests` covers availability for each engine.
- Not covered by tests: the download through the signed model helper, and model loading and transcription in the signed speech helper; those need the signed app and the network.
