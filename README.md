# NixTalk

NixTalk is a small macOS menu bar app for offline voice typing and text rewriting. It needs no network, no API and no extra installs at run time.

## Features

- Voice typing: hold Right Option (or press to start and stop, set in Settings), talk, and the text is pasted at the cursor. Speech is turned into text with NVIDIA Parakeet TDT 0.6B v3 (CoreML, through FluidAudio).
- Fix selected text: select text and tap Right Command. Pick a tone (Fix grammar, Professional, Friendly, Concise, Casual) and the selection is replaced. The rewrite runs on Qwen2.5-1.5B-Instruct Q4_K_M through llama.cpp with Metal.
- Auto-correct dictation: when on, every dictation is rewritten with the default tone before it is pasted.
- Settings: hotkeys (a key combo or a single modifier key), hotkey mode, default tone, auto-correct, launch at login.

## Requirements

- macOS 14 or later, Apple Silicon
- Xcode with Swift 5.10 or later

## Setup

The model files and the llama.cpp framework are not in the repo. Put them here before building:

- `vendor/llama.xcframework` from the llama.cpp release `llama-b12722-xcframework.zip` (https://github.com/ggml-org/llama.cpp/releases/tag/b12722)
- `models/parakeet/` with the Parakeet TDT 0.6B v3 CoreML files (`Preprocessor.mlmodelc`, `Encoder.mlmodelc`, `Decoder.mlmodelc`, `JointDecisionv3.mlmodelc`, `parakeet_vocab.json`) from https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml
- `models/qwen2.5-1.5b-instruct-q4_k_m.gguf` from https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF

## Build

```
./build.sh
```

The app is written to `build/NixTalk.app` with all models inside `Contents/Resources`. The version comes from the `VERSION` file.

## Permissions

On first run NixTalk asks for Microphone and Accessibility permission. Accessibility is needed to read the selected text, watch the modifier hotkeys and paste.

## Self-test

```
build/NixTalk.app/Contents/MacOS/NixTalk --selftest <audio file>
build/NixTalk.app/Contents/MacOS/NixTalk --selftest-text "some text" "more text"
```

The log is written to `~/Library/Logs/NixTalk.log`.
