# Third-party notices

Volant's own source is covered by the root `LICENSE`. The following notices cover code adapted
from other projects, which keeps its upstream license.

## Hex

`Core/Sources/VolantCore/Dictation/SpokenNumbers.swift`, `SpokenPunctuation.swift` and
`SpokenLists.swift`, and their tests in `Core/Tests/VolantCoreTests/SpokenNumbersTests.swift`,
`SpokenPunctuationTests.swift` and `SpokenListsTests.swift`, are adapted from Hex
(https://github.com/anomalyco/hex, `ios/HEXShared/Formatting` and
`ios/HEXMobileTests/TranscriptCleanupTests.swift` at commit f5819f4). Hex's settings types and
the tests of its style pipeline were left out; the formatting rules are unchanged. The app ships
the license as `Volant/Resources/Licenses/Hex-LICENSE.txt` and credits Hex in Settings › About.
`Core/Sources/VolantCore/Dictation/LiveTranscriptWindow.swift` is adapted from Hex's
`ios/HEXKeyboard/ParakeetLiveTranscriber.swift` at commit 1308357, with a shorter pass interval and
a stricter freezing rule (docs/dictation-parakeet.md).

License: MIT

```
MIT License

Copyright (c) 2026 Christopher Langton

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## FluidAudio and Parakeet Ultra

`VolantSpeechHost`, which runs Parakeet for dictation, links FluidAudio by FluidInference
(https://github.com/FluidInference/FluidAudio), Apache License 2.0, shipped as
`Volant/Resources/Licenses/FluidAudio-LICENSE.txt`. Volant does not ship the Parakeet Ultra model;
the model helper downloads FluidInference's files unchanged when the owner asks. The model's
attribution (CC BY 4.0: NVIDIA, Moondream, FluidInference) is shipped as
`Volant/Resources/Licenses/Parakeet-NOTICE.txt` and shown in Settings › About.
