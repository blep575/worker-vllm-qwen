# Qwen4-compatible vLLM nightly image, with the RunPod Serverless wrapper.
# The dedicated qwen4 image includes the vLLM/Transformers stack needed by
# Qwen4's qwen4_moe architecture. Do not replace this with v0.35.0.
FROM vllm/vllm-openai:qwen4

COPY builder/requirements.txt /requirements.txt
RUN python3 -m pip install --no-cache-dir -r /requirements.txt

# Persistent Hugging Face and vLLM caches when /runpod-volume is backed by a
# RunPod Network Volume. Without one, these remain on the container filesystem.
ENV BASE_PATH=/runpod-volume \
    HF_HOME=/runpod-volume/huggingface-cache/hub \
    HUGGINGFACE_HUB_CACHE=/runpod-volume/huggingface-cache/hub \
    HF_DATASETS_CACHE=/runpod-volume/huggingface-cache/datasets \
    VLLM_CACHE_ROOT=/runpod-volume/vllm-cache \
    HF_HUB_ENABLE_HF_TRANSFER=0 \
    TOKENIZERS_PARALLELISM=false \
    VLLM_USE_RUST_FRONTEND=1

# Model-specific defaults for one 96 GB RTX PRO 6000 Blackwell worker.
ENV MODEL_NAME=nokeepai/Qwen4-35B-A3B-Unbound \
    MODEL_REVISION=v1.4 \
    DTYPE=bfloat16 \
    MAX_MODEL_LEN=auto \
    GPU_MEMORY_UTILIZATION=0.95 \
    MAX_NUM_SEQS=4 \
    MAX_NUM_BATCHED_TOKENS=8192 \
    MAX_CONCURRENCY=4 \
    TENSOR_PARALLEL_SIZE=1 \
    ENABLE_PREFIX_CACHING=true \
    ENABLE_AUTO_TOOL_CHOICE=true \
    TOOL_CALL_PARSER=qwen4 \
    REASONING_PARSER=qwen4 \
    TRUST_REMOTE_CODE=true \
    VLLM_EXTRA_ARGS="--language-model-only --disable-flashinfer-autotune" \
    VLLM_ENGINE_READY_TIMEOUT_S=1800 \
    VLLM_STARTUP_TIMEOUT=3600 \
    REQUEST_TIMEOUT=3600

COPY src /src
ENTRYPOINT ["python3", "/src/main.py"]
