# Qwen4 Unbound on RunPod Serverless

A RunPod Serverless worker for **nokeepai/Qwen4-35B-A3B-Unbound**, using the
dedicated Qwen4 vLLM image and RunPod's current subprocess/proxy worker
architecture.

This replaces the older worker implementation that embedded vLLM Python
internals and pinned an incompatible vLLM/Transformers stack. The container
starts `vllm serve` as a subprocess and proxies RunPod jobs to its OpenAI API.

## Model and runtime

- Model: `nokeepai/Qwen4-35B-A3B-Unbound`
- Revision: `v1.4`
- Weights: BF16
- Base image: `vllm/vllm-openai:qwen4` (Qwen4-compatible nightly)
- GPU target: one NVIDIA RTX PRO 6000 Blackwell, 96 GB
- Context: `--max-model-len auto`, allowing vLLM to size the context to the
  available KV cache rather than promising an unsupported fixed 1M context
- Text-only: skips the vision encoder for SillyTavern text roleplay
- Tool/reasoning parsers: `qwen4` for both tool calling and reasoning, matching the Unbound
  v1.4 serving example

The BF16 checkpoint has approximately 72.7 GB of GPU-resident model weights
and a roughly 41 GB N-gram table that is normally kept in host RAM. A 96 GB
GPU is the intended single-GPU target, but the worker also needs sufficient
system RAM and container/network-volume storage. The model download is about
113.65 GB in total.

## Build and publish

Build for RunPod's Linux x86-64 workers and push the image to a registry your
RunPod endpoint can pull from:

```bash
docker buildx build --platform linux/amd64 \
  -t YOUR_REGISTRY/qwen4-unbound-runpod:latest --push .
```

For Docker Hub, `YOUR_REGISTRY` can be your Docker Hub username. Keep the
repository public or configure registry credentials in RunPod.

A GitHub Actions workflow is included at `.github/workflows/build-qwen4.yml`.
It builds this Dockerfile for `linux/amd64` and publishes two tags to GitHub
Container Registry (GHCR):

- `ghcr.io/blep575/worker-vllm-qwen:qwen4-unbound`
- `ghcr.io/blep575/worker-vllm-qwen:sha-<commit>`

Run it from the repository's **Actions → Build and publish Qwen4 RunPod
worker → Run workflow** page. The workflow also runs on subsequent pushes to
this branch that change the Dockerfile, builder requirements, or source code.
After the first publish, make the GHCR package public (or configure registry
credentials in RunPod) before using it as the endpoint image.

## Configure the RunPod Serverless endpoint

1. Set the container image to the image you just pushed.
2. Select one **RTX PRO 6000 Blackwell 96 GB** GPU per worker.
3. Attach a Network Volume of **at least 150 GB, preferably 200 GB**, mounted
   at `/runpod-volume`. The BF16 model download is about 113.65 GB; the extra
   space leaves room for cache metadata and future revisions. The first start
   downloads the model; later starts can reuse the cache.
4. Give the container disk enough room for the vLLM image and temporary files.
   Keep model weights and compile caches on the Network Volume.
5. Set worker concurrency to 4 or lower initially. Scale the maximum worker
   count separately according to your budget and expected simultaneous users.

The Dockerfile supplies working defaults. The most important ones are:

| Variable | Default | Purpose |
|---|---:|---|
| `MODEL_NAME` | `nokeepai/Qwen4-35B-A3B-Unbound` | Hugging Face model |
| `MODEL_REVISION` | `v1.4` | Pin the Unbound release |
| `DTYPE` | `bfloat16` | Preserve the BF16 checkpoint |
| `MAX_MODEL_LEN` | `auto` | Fit context to available KV cache |
| `GPU_MEMORY_UTILIZATION` | `0.95` | vLLM GPU memory target |
| `MAX_NUM_SEQS` | `4` | Sequences per scheduler iteration |
| `MAX_NUM_BATCHED_TOKENS` | `8192` | Initial batch-token budget |
| `MAX_CONCURRENCY` | `4` | RunPod job concurrency |
| `ENABLE_PREFIX_CACHING` | `true` | Reuse shared prompt prefixes |
| `ENABLE_AUTO_TOOL_CHOICE` | `true` | Enable tool calls |
| `TOOL_CALL_PARSER` | `qwen3_coder` | Unbound v1.4 tool parser |
| `REASONING_PARSER` | `qwen4` | Parse Qwen4 reasoning output |

The worker also sets `VLLM_ENGINE_READY_TIMEOUT_S=1800` for first-start kernel
initialization and `VLLM_STARTUP_TIMEOUT=3600` for model loading. Do not
remove these until you have confirmed cold starts complete reliably.

## SillyTavern connection

Choose **Chat Completion → Custom OpenAI-compatible** (or the equivalent
OpenAI-compatible provider in your SillyTavern version).

- **API URL:** `https://api.runpod.ai/v2/YOUR_ENDPOINT_ID/openai/v1`
- **API key:** your RunPod API key
- **Model:** `nokeepai/Qwen4-35B-A3B-Unbound`
- **Streaming:** enabled

The endpoint's OpenAI-compatible routes are served through RunPod's
`/openai/v1` path. The worker supports streaming chat completions.

## Troubleshooting

- **`qwen4_moe` architecture is unknown:** verify the image is
  `vllm/vllm-openai:qwen4`. The older vLLM 0.35.0 image does not provide the
  required Qwen4 architecture support.
- **Model download fails:** check the Network Volume mount, available storage,
  and Hugging Face connectivity. This repository is public; no HF token should
  normally be required.
- **Startup times out during the first launch:** retain the 1800-second engine
  ready timeout and 3600-second worker startup timeout. The first launch may
  download the large checkpoint and compile kernels.
- **CUDA out of memory:** keep one GPU, reduce `MAX_NUM_SEQS` to 2, or reduce
  `MAX_MODEL_LEN` to a fixed value such as `65536`. Do not switch the
  checkpoint to FP8 unless you intentionally want a different precision.

## Upstream

The RunPod serverless wrapper code in `src/` is adapted from
[runpod-workers/worker-vllm](https://github.com/runpod-workers/worker-vllm)
and retains its MIT license. Qwen4 runtime requirements follow the
[official vLLM Qwen4 recipe](https://recipes.vllm.ai/Qwen/Qwen4-35B-A3B)
and the [Unbound v1.4 model card](https://huggingface.co/nokeepai/Qwen4-35B-A3B-Unbound).
