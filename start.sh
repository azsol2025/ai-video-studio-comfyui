#!/usr/bin/env bash
# Entry point for the Vast.ai / RunPod image. Downloads the files the shipped
# graphs need into the mounted disk (once per instance) and starts ComfyUI on
# port 3000 so the app can reach /system_stats and /prompt.
set -euo pipefail

PORT="${COMFY_PORT:-3000}"
COMFY_DIR="${COMFY_DIR:-/opt/ComfyUI}"
MODELS="${COMFY_MODELS_DIR:-/opt/comfy/models}"

mkdir -p "$MODELS/checkpoints" "$MODELS/diffusion_models" \
         "$MODELS/text_encoders" "$MODELS/vae" "$MODELS/loras" \
         "$MODELS/upscale_models"

download() {
  local url="$1" target="$2"
  [ -s "$target" ] && return 0
  mkdir -p "$(dirname "$target")"
  echo "endirilir: $url"
  curl -fL --retry 3 --retry-delay 5 -o "$target.part" "$url"
  mv "$target.part" "$target"
}

# The rented disk is billed, so a file set that cannot fit is refused before the
# first byte is written instead of failing halfway with a full disk.
free_gb() {
  df -Pk "$1" 2>/dev/null | awk 'NR==2 {printf "%d", $4/1024/1024}'
}

require_space() {
  local need="$1" label="$2" have
  have="$(free_gb "$MODELS")"
  if [ -n "$have" ] && [ "$have" -lt "$need" ]; then
    echo "XƏTA: $label üçün ~$need GB boş disk lazımdır, $MODELS-də $have GB var." >&2
    echo "Disk həcmini artır (VAST_DISK_GB / RUNPOD_DISK_GB) və ya " \
         "AIVS_SKIP_LTX2=true ilə yalnız Wan fayllarını endir." >&2
    exit 1
  fi
  echo "disk: $label üçün $have GB boşdur (tələb ~$need GB)"
}

# --- Wan 2.2 TI2V-5B -------------------------------------------------------
# The graph loads the GGUF Q8_0 file through UnetLoaderGGUF (ComfyUI-GGUF).
# Earlier versions downloaded the fp16 safetensors here, but the graph asked for
# the GGUF name, so the loader failed with «value not in list» on the first
# rented card. 5.4 + 6.7 + 1.4 GB in total.
WAN_GGUF="${AIVS_WAN_GGUF:-Wan2.2-TI2V-5B-Q8_0.gguf}"
if [ "${AIVS_SKIP_WAN:-false}" != "true" ]; then
  require_space 14 "Wan 2.2 TI2V-5B (5.4 + 6.7 + 1.4 GB)"
  download "https://huggingface.co/QuantStack/Wan2.2-TI2V-5B-GGUF/resolve/main/${WAN_GGUF}" \
    "$MODELS/diffusion_models/${WAN_GGUF}"
  download "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors" \
    "$MODELS/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
  download "https://huggingface.co/Comfy-Org/Wan_2.2_ComfyUI_Repackaged/resolve/main/split_files/vae/wan2.2_vae.safetensors" \
    "$MODELS/vae/wan2.2_vae.safetensors"
fi

# --- LTX-2 19B (video + synchronized audio) --------------------------------
# 27.1 GB checkpoint + 13.2 GB Gemma 3 fp8 encoder = ~40 GB, so it is skipped
# with AIVS_SKIP_LTX2=true when only Wan is wanted. The old file names
# (ltx-av-step-1751000_vocoder_24K, the Gemma QAT folder) answer 404 on
# 2026-12-08 and are replaced by the files that do exist.
LTX2_CKPT="${AIVS_LTX2_CHECKPOINT:-ltx-2-19b-dev-fp8.safetensors}"
LTX2_TEXT="${AIVS_LTX2_TEXT_ENCODER:-gemma_3_12B_it_fp8_scaled.safetensors}"
if [ "${AIVS_SKIP_LTX2:-false}" != "true" ]; then
  require_space 41 "LTX-2 19B (27.1 + 13.2 GB)"
  download "https://huggingface.co/Lightricks/LTX-2/resolve/main/${LTX2_CKPT}" \
    "$MODELS/checkpoints/${LTX2_CKPT}"
  download "https://huggingface.co/Comfy-Org/ltx-2/resolve/main/split_files/text_encoders/${LTX2_TEXT}" \
    "$MODELS/text_encoders/${LTX2_TEXT}"
fi

# --listen 0.0.0.0 is required: Vast's port mapping and RunPod's proxy reach the
# container from outside.
exec python "$COMFY_DIR/main.py" \
  --listen 0.0.0.0 --port "$PORT" \
  --extra-model-paths-config /opt/aivs/extra_model_paths.yaml \
  ${COMFY_ARGS:-}
