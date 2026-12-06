# Third-Party Licenses & Disclaimer

NixTalk's source code is 100% MIT-licensed Swift with **zero third-party code dependencies** (Apple system frameworks only).

Any third-party speech models or external assets downloaded separately by the user inside the app are **not** covered by NixTalk's MIT license. They remain the property of their respective owners and are subject to their own respective licenses.

## NVIDIA Parakeet TDT 0.6B v3 (CoreML)

- **Original model:** https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3
- **CoreML weights:** https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml
- **Attribution:** NVIDIA Corporation & FluidInference
- **License:** Creative Commons Attribution 4.0 International (CC BY 4.0) — https://creativecommons.org/licenses/by/4.0/

No model weights are bundled in the NixTalk repository or app distribution; NixTalk downloads them directly to `~/Library/Application Support/NixTalk/models/parakeet-v3` on user request without modification.
