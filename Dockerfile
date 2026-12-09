# One ComfyUI server image for every marketplace that rents a bare GPU
# (Vast.ai, RunPod). SaladCloud uses deploy/salad/ because its gateway expects
# its own base image; this one is the same ComfyUI API surface on port 3000.
#
#   docker build -t ghcr.io/<owner>/ai-video-studio-comfyui:latest deploy/cloud
#
# The CI workflow .github/workflows/gpu-image.yml builds and pushes this image
# automatically, so the app's VAST_IMAGE / RUNPOD_IMAGE defaults point at a
# reproducible tag instead of asking the user to run Docker by hand.
#
# A GHCR package is private by default. Vast.ai pulls an image anonymously, so
# either the package must be public (Packages → Package settings → Change
# visibility) or the owner stores `VAST_IMAGE_LOGIN` ("-u USER -p TOKEN ghcr.io"),
# which the Vast adapter sends as `image_login`. Otherwise the pull answers 403.
FROM ghcr.io/saladtechnologies/comfyui-api:comfy0.35.0-api1.19.2-torch2.13.0-cuda13.0-runtime

USER root
RUN apt-get update \
 && apt-get install -y --no-install-recommends git curl ca-certificates ffmpeg \
 && rm -rf /var/lib/apt/lists/*

# Wan 2.2 loads a GGUF checkpoint: the loader is a custom node, not ComfyUI
# core, and the Q8_0 file the graph names is the one start.sh downloads.
RUN git clone --depth 1 https://github.com/city96/ComfyUI-GGUF.git \
      /opt/ComfyUI/custom_nodes/ComfyUI-GGUF \
 && pip install --no-cache-dir -r /opt/ComfyUI/custom_nodes/ComfyUI-GGUF/requirements.txt

# LTX-2's official template writes its result with VHS_VideoCombine.
RUN git clone --depth 1 https://github.com/Kosinkadink/ComfyUI-VideoHelperSuite.git \
      /opt/ComfyUI/custom_nodes/ComfyUI-VideoHelperSuite \
 && pip install --no-cache-dir -r \
      /opt/ComfyUI/custom_nodes/ComfyUI-VideoHelperSuite/requirements.txt

# The LTX-2 graph needs nodes that are not in ComfyUI core: MultimodalGuider,
# GuiderParameters, LTXVGemmaCLIPModelLoader (Lightricks pack) and, for the
# image-to-video branch, the pack's own guide helpers.
RUN git clone --depth 1 https://github.com/Lightricks/ComfyUI-LTXVideo.git \
      /opt/ComfyUI/custom_nodes/ComfyUI-LTXVideo \
 && pip install --no-cache-dir -r \
      /opt/ComfyUI/custom_nodes/ComfyUI-LTXVideo/requirements.txt

COPY extra_model_paths.yaml /opt/aivs/extra_model_paths.yaml
COPY start.sh /opt/aivs/start.sh
RUN chmod +x /opt/aivs/start.sh

# 3000 is the port the panel expects (cloud_providers.PORT = 3000, RunPod
# publishes 3000/http); the app polls /system_stats and posts /prompt there.
EXPOSE 3000
ENTRYPOINT ["/opt/aivs/start.sh"]
