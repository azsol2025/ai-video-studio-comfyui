# Universal AI Video Studio — ComfyUI server image

Public container image for the GPU marketplaces that rent a bare card
(Vast.ai, RunPod):

```
ghcr.io/azsol2025/ai-video-studio-comfyui:latest
```

It is built from the sources in this repository only:

| File | Purpose |
| --- | --- |
| `Dockerfile` | ComfyUI 0.35.0 API base + `ComfyUI-GGUF`, `ComfyUI-VideoHelperSuite`, `ComfyUI-LTXVideo`, ffmpeg |
| `start.sh` | Downloads the model files the shipped graphs name, then serves ComfyUI on `0.0.0.0:3000` |
| `extra_model_paths.yaml` | Points ComfyUI at the mounted model disk |

Model weights are **not** in the image; `start.sh` fetches them from Hugging
Face into the mounted disk on first start.

The image holds no API key, token or user data. The application itself lives in
a private repository; this one only publishes the server image.
