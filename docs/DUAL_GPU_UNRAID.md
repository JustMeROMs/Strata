# Qwen4-35B-A3B Compact and Balanced split over two older NVIDIA cards: GTX 1660, RTX 20xx and RTX 30xx, mixed (Unraid, Docker)

**Tested with 2 x GTX 1660 SUPER, split.**

This fork runs **Qwen4-35B-A3B** (Compact, Balanced or Ultra) split over **two NVIDIA cards**, in Docker, on a home server.
The released Strata runs these Qwen4 builds on **one** card and silently drops the second one. This fork's change
(commit `0673706`, [#8565](https://github.com/Niko1221/Strata/issues/8565)) moves them to Strata's main engine, which splits
the model's layers over the cards. If that cannot be done, Strata stays on one card and says why in one line.

![Strata's Monitor tab: Qwen4-35B-A3B Compact on two GTX 1660 SUPER](media/dual-gpu-monitor.png)

<sub>Strata's Monitor tab on the test server: both cards in use (5.4 + 5.3 GB), decode 37.5 tok/s, prefill 79 tok/s, 77% of prompt tokens from the cache.</sub>

> **Status: experimental.** Measured on one server (two GTX 1660 SUPER, below). Other cards in the table are built for,
> not tested. Read [Known limits](#known-limits) before you rely on it.

> **On this page:** [Models](#which-models) · [Cards](#which-cards) · [Where it runs](#where-it-runs) · [Quick start](#quick-start-one-command) ·
> [Step by step](#step-by-step) · [The dashboard](#open-the-strata-dashboard) · [The API key](#the-api-key) · [Tests to run](#tests-to-run) · [Results](#measured-results) ·
> [Troubleshooting](#troubleshooting) · [Known limits](#known-limits) · [License](#license-and-credits)

## Which models

| Qwen4-35B-A3B build | Expert weights | Status |
| --- | ---: | --- |
| **Compact** | 8.0 GB | **Tested** (results below) |
| **Balanced** | 18.2 GB | Same build and steps (`MODEL=Balanced`), not tested yet. Strata makes it for a 24 GB card: on two 6 GB cards most of it runs from system RAM, so expect it to be slower than Compact; a 12 GB card plus a 6 GB card fits it better |
| Ultra | 23.3 GB | Supported by the same code, not tested; needs more memory than these cards have |

The expert sizes are Strata's own figures (`terminal/strata_control/qwen4_family.py`). Switching models needs no rebuild:
change `MODEL` and start again; the new model downloads and is prepared once.

## Which cards

The build in this guide makes machine code for two NVIDIA generations: **Turing** (architecture `75`: GTX 16 and RTX 20)
and **Ampere** (`86`: RTX 30). Any two of these cards can be mixed.

| Card | Memory | Status |
| --- | --- | --- |
| GTX 1660 SUPER | 6 GB | **Tested** (two cards, results below) |
| GTX 1660 / 1660 Ti | 6 GB | Built for, not tested |
| RTX 2060 | 6 GB or 12 GB | Built for, not tested |
| RTX 2060 SUPER | 8 GB | Built for, not tested |
| RTX 2070 / 2070 SUPER | 8 GB | Built for, not tested |
| RTX 2080 / 2080 SUPER | 8 GB | Built for, not tested |
| RTX 2080 Ti | 11 GB | Built for, not tested |
| RTX 3060 | 12 GB (also an 8 GB desktop version; 6 GB is the laptop chip) | Built for, not tested |

What to expect from each kind of card (from reading the engine source, not measured):

- **Memory matters most.** The part of the model that does not fit on the cards is worked on from system RAM, which is
  slower. Two 6 GB cards (12 GB) fit Compact well; Balanced is made for a 24 GB card and spills a lot on 12 GB.
- **RTX 30 cards get Strata's fastest code.** Most of the engine's fast GPU paths need architecture 8.0 or newer.
  GTX 16 and RTX 20 cards run the older paths. An RTX 3060 should help prompt reading (prefill) the most.
- **Put the biggest or newest card in the full-width (x16) slot** and make it the main card. Strata puts the main card
  last in the split: `GPUS=0,1` makes card 1 the main card. A card in an x4 slot works, but use it as the helper.

## Where it runs

| Host | Status |
| --- | --- |
| **Unraid** with the Nvidia Driver plugin (driver 580.196.07) | **Tested** |
| **Proxmox**: a Linux VM with both cards passed through, or an LXC container with the host's driver | **Not tested yet.** It should work the same way (Docker inside the VM or container) |
| Any other Linux x86-64 PC with Docker, the [NVIDIA Container Toolkit](https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html) and driver 580+ | Should work, not tested |
| Windows (native) | **No**: these are Linux programs. Windows needs its own build. |
| Docker Desktop on Windows (WSL 2) | Not tested |

You need: NVIDIA driver **580 or newer** (`nvidia-smi` shows it), about **50 GB free** for the model and its one-time
conversion, and an internet connection for the build and the model download.

There is **no ready-made download or installer** for this fork yet: you build it once on the server, with the script below.

## Quick start (one command)

In the Unraid terminal (the `>_` icon at the top right of the Unraid web page):

```sh
mkdir -p /mnt/user/appdata/strata-build && cd /mnt/user/appdata/strata-build
wget -O strata.tar.gz https://github.com/JustMeROMs/Strata/archive/refs/heads/main.tar.gz
tar xzf strata.tar.gz && cd Strata-main
sh tools/docker/unraid-q4-dual.sh
```

Keep the terminal open. The script builds the image and the Qwen4 engine (about 1 to 2 hours on a Ryzen 9 3950X), makes
an API key, starts the container on port **8085** and prints the address. Then watch the first start:

```sh
docker logs -f strata-q4
```

Options go in front of the command, for example a different model or port:

```sh
MODEL=Balanced PORT=8090 sh tools/docker/unraid-q4-dual.sh
```

| Variable | Default | What it does |
| --- | --- | --- |
| `ARCHS` | `75;86` | Card generations to build for (`75` = GTX 16 / RTX 20, `86` = RTX 30). One value builds faster. |
| `MODEL` | `Compact` | `Compact`, `Balanced` or `Ultra` |
| `GPUS` | `0,1` | Cards as `nvidia-smi` numbers them; the last one is the main card |
| `PORT` | `8085` | Port on the server |
| `NAME` | `strata-q4` | Container name |
| `DATA` | `/mnt/user/appdata/strata-q4` | Model files, settings and the key |
| `API_KEY` | made for you | Use your own key |
| `REPLACE=1` | off | Replace an existing container (the model files are kept) |
| `SKIP_BUILD=1` | off | Only start the container (the image and `out-q4lite/` already exist) |

If another Strata already uses the cards, stop it first (Unraid: **Docker** tab, the container's icon, **Stop**).
Only one can use the cards at a time.

## Step by step

The same steps the script runs, if you want to do them one at a time. Run them in the source folder.

**1. Build the image** (20 to 60 minutes):

```sh
docker build -t strata:q4-dual --build-arg STRATA_COMMIT=<commit> --build-arg CUDA_ARCHITECTURES="75;86" \
  --build-arg BUILD_HY4=0 --build-arg BUILD_INKLING=0 --build-arg BUILD_VISION=0 -f tools/docker/Dockerfile.src .
```

`<commit>` is the commit the folder is from (`git rev-parse HEAD`). A downloaded archive has none: any 40 hex digits work (the build only records it), for example 40 zeros.
It is done when the output ends with `naming to docker.io/library/strata:q4-dual`.

**2. Build the Qwen4 engine package** (30 to 60 minutes). The image's main engine cannot read Qwen4 packs; the Qwen4
engine package can. The released one (0.1.77) is too old for the pack this fork writes, so it is built from source:

```sh
docker run --rm -v "$PWD":/src -w /src nvidia/cuda:13.0.0-devel-ubuntu24.04 bash -c 'apt-get update && apt-get install -y --no-install-recommends build-essential git python3 python3-venv python3-pip libgomp1 libatomic1 unzip && python3 -m venv /venv && /venv/bin/pip install --no-cache-dir -r terminal/requirements.txt -r terminal/requirements-build.txt && export PATH=/venv/bin:$PATH && SHAPE=q4_lite VARIANT=cuda13 ARCHS="75;86" Q4LITE_ARCHS="75;86" BUILD_VISION=0 STRATA_KEEP_SYMBOLS=0 OUT=/src/out-q4lite PYTHON=/venv/bin/python sh tools/packaging/build_cuda_linux.sh'
```

It is done when the last line says `built: /src/out-q4lite`.

**3. Make a key, create the container, copy the Qwen4 engine in, start it:**

```sh
KEY=$(openssl rand -hex 24); echo "YOUR KEY IS: $KEY"
docker create --name strata-q4 --runtime=nvidia --gpus all -p 8085:8080 --ulimit memlock=-1:-1 --shm-size 2g --stop-timeout 120 -v /mnt/user/appdata/strata-q4:/data -e FAMILY=qwen4-35b-a3b -e MODEL=Compact -e GPUS=0,1 -e STRATA_QWEN4_ON_MAIN=1 -e STRATA_BIND=0.0.0.0 -e API_KEY=$KEY strata:q4-dual
docker cp out-q4lite/. strata-q4:/opt/strata/components/shapes/q4_lite/engine/
docker start strata-q4 && docker logs -f strata-q4
```

Save the key it prints. `STRATA_QWEN4_ON_MAIN=1` turns the two-card route on (the released engines do not declare it
themselves).

**4. Check it.** The log ends with `Strata is serving.` and shows both cards near the top, for example:

```
Main: GPU 2 (--gpu 1) GTX 1660 SUPER. Helper: GPU 1 (--gpu 0) GTX 1660 SUPER.
Engine for Qwen Qwen4-35B-A3B 0.1.78 (cuda) is installed.
```

Both cards should hold part of the model:

```sh
nvidia-smi --query-gpu=index,name,memory.used,memory.total --format=csv
```

The log says port 8080: that is inside the container. From your network it is the port you published (8085).

## Open the Strata dashboard

Strata's own web page is the dashboard: chat with the model and watch it work. It runs in the container, nothing to install.

1. On any computer on your network, open **`http://<server-ip>:8085`** (the server's address, for example
   `http://192.168.0.10:8085`; the Unraid web page shows it). Use the port you published if you changed it.
2. Click **About**, then **Settings**, and paste the **API key** ([below](#the-api-key)). Until then the page says
   "API key needed" or "Connecting…".
3. The tabs:
   - **Chat**: talk to the model. **Chat settings** has Thinking, temperature and the other options.
   - **Monitor**: the live numbers. **Speed** (decode and prefill tok/s), **VRAM** per card, **GPU load**, **PCIe** slot
     width per card, **Recent requests** (one row per request: prompt, reused, output, prefill and decode tok/s, VRAM hit
     rate, duration) and **Conversation cache** (how much of each prompt came from the cache).
   - **About**: version, settings and the key.

The same numbers in the terminal, without a browser:

```sh
docker exec -it strata-q4 strata monitor          # live; q leaves it, the server keeps running
docker exec strata-q4 strata monitor --once       # one snapshot
```

The page is served on your network only. To reach it from outside your home, use a VPN such as Tailscale or WireGuard
rather than opening the port on your router; anyone with the address and the key can use the model.

## The API key

Every request needs the key, sent as `Authorization: Bearer <key>`. Only `GET /health` answers without one.

**Make one** (any 16 characters or more; this makes 48):

```sh
openssl rand -hex 24
```

**Find the key a running server uses:**

```sh
docker exec strata-q4 strata launch --show-key --preset docker
cat /mnt/user/appdata/strata-q4/api-key.txt      # if you used the script
```

**Put it in:**

| Where | How |
| --- | --- |
| Strata's web page (`http://<server-ip>:8085`) | **About** tab, **Settings**, **API key** box. It is saved in that browser only. |
| Hermes Agent | `~/.hermes/config.yaml`: `base_url` set to `http://<server-ip>:8085/v1`; the key in the environment variable `OPENAI_API_KEY` (Unraid: the Hermes container, **Edit**, the variable). `docker exec strata-q4 strata connect hermes --url http://<server-ip>:8085 --show-key` prints the whole file. |
| Other OpenAI-compatible apps | Base URL `http://<server-ip>:8085/v1`, API key = your key, model name from `GET /v1/models` |
| Anthropic-compatible apps (Claude Code) | Base URL `http://<server-ip>:8085` (no `/v1`), same key |
| `curl` | `curl -H "Authorization: Bearer <key>" http://<server-ip>:8085/v1/models` |

To change the key, recreate the container with a new `API_KEY` (or run the script again with `REPLACE=1 API_KEY=<new key>`).
The model files stay.

## Tests to run

Four tests in Strata's web page. Each one measures one speed. In **Chat settings** set **Thinking: Off** first, so thinking
time is not mixed in. After each test, the **Monitor** tab shows the numbers in **Recent requests**.

1. **Decode (writing).** New chat:
   `Write a complete single-file Python command-line to-do list app. Include: add, list, complete, delete, search, priorities, due dates, saving to a JSON file, colored output, and full argparse help. Write the whole program with comments, at least 300 lines. Output only the code.`
   A long answer from a short prompt: note **Decode t/s**. Copy the code it wrote.
2. **Follow-up from the cache.** Same chat: `Add an "export to CSV" command. Show only the new and changed functions.`
   Note the seconds before the first word (most of the chat comes from the cache).
3. **Prefill (reading), cold.** New chat: paste the code from test 1 (three times for a bigger test), then
   `In exactly 3 bullet points, say what the program does. Nothing else.` Note **Prefill t/s**.
4. **Prefill on top of a long chat.** Same chat: paste the code once more, then `List every function name in the code, one per line.`

The exact timings of every request:

```sh
curl -s -H "Authorization: Bearer <key>" "http://<server-ip>:8085/metrics?requests=all"
```

Per request: `prompt_read` (new tokens read), `prompt_ms`, `reused` (tokens from the cache), `decode_tok_s`, `hit_rate`
(share of expert reads served from the cards).

## Measured results

**Measured on:** 2026-12-12. Unraid, AMD Ryzen 9 3950X (16 cores), 128 GB DDR4, two **GTX 1660 SUPER** 6 GB (card 0 in a
PCIe 3.0 x4 slot, card 1 in x16), NVIDIA driver 580.196.07. Image built from this fork (engine 0.1.78, CUDA 13,
architectures `75;86`), Qwen4-35B-A3B **Compact**, 128K context, KV int8, MTP drafting on, Thinking off. One run of each test.

| Test | New tokens read | Prefill | First word after | Output | Decode |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1. Write the app | 86 | (too small to measure) | 2.1 s | 3,513 tokens | **35.5 tok/s** |
| 3. Big paste, cold | 3,469 | **86 tok/s** | 40.3 s | 1,637 tokens | 36.9 tok/s |
| 4. Paste on top | 588 (3,547 from cache) | 74 tok/s | 7.9 s | 205 tokens | 35.1 tok/s |
| 2. Follow-up | 199 (4,131 from cache) | 58 tok/s | 3.5 s | 780 tokens | 36.5 tok/s |
| More chat in the same session | 264 (4,326 from cache) | 58 tok/s | about 5 s | 1,496 tokens | 36.1 tok/s |
| More chat in the same session | 1,386 (4,586 from cache) | 80 tok/s | about 17 s | 1,566 tokens | 35.8 tok/s |
| More chat in the same session | 606 (5,968 from cache) | 75 tok/s | about 8 s | 7,337 tokens | **39.6 tok/s** |

Across the run (8 requests): 22,640 prompt tokens came from the cache (77%, as the Monitor counts it); expert reads served from the cards (`hit_rate`) **88 to 95%**; MTP drafts accepted 441 of 803 (55%, first 5 requests);
VRAM 5.4 + 5.3 GB of 12 GB; system RAM used about 18 GB.

**Before, on the same server** (released Strata 0.1.73, Qwen3.8-Flash-Next IQ2_XS, the same two cards with the second
card as an expert-cache helper, from a day of Hermes Agent sessions): decode about **27 to 29 tok/s** on long answers,
prefill about **55 to 100 tok/s**, expert hit rate **40 to 77%**, system RAM about 90 GB.

These two are **not a like-for-like comparison**: a different model, and the earlier numbers came from Hermes sessions at
50K to 85K tokens of context, which slows prefill. The decode gain held across every request (35.1 to 39.6 tok/s). Prefill is still the slow
part on these cards: a cold 16.7K-token Hermes start would still take about 2.5 to 3 minutes.

## Troubleshooting

| You see | Why | Fix |
| --- | --- | --- |
| `pull access denied for strata` | The image build did not finish, so Docker looked for it online | Run the build again and read its last lines: `docker images | grep strata` must list `strata:q4-dual` |
| `refusing to package: … RUNPATH / RPATH` at the end of the image build | Fixed in this branch's `Dockerfile.src` (patchelf) | Use this branch's files |
| `native_experts.txt is v6; this engine reads up to v5` | The container used the released Qwen4 engine (0.1.77) | Build the Qwen4 engine package (step 2) and copy it in (step 3), then `docker start strata-q4` |
| Download shows the same line for many minutes | The log does not redraw progress lines | `du -sm /mnt/user/appdata/strata-q4` twice a minute apart: a bigger number means it is still going |
| Container stops with `Exited (6)` | The log says why | `docker logs --tail 40 strata-q4 2>&1` |
| One card shows almost no memory used | The model runs on one card | Check the log for a line that says it stays on one card, and the reason |

## Known limits

- Experimental and measured on one server. The cards marked "built for" have not been run.
- No pictures: the picture reader is left out of this build (`BUILD_VISION=0`).
- The Qwen4 engine package is copied into the container, not the data folder. If you remove the container (`docker rm`),
  copy it in again (step 3) or run the script with `SKIP_BUILD=1`.
- Prefill on GTX 16 and RTX 20 cards stays slow (about 60 to 100 tok/s measured above); an RTX 30 card should help most.
- New sessions of some agents (Hermes Agent) start with nothing from the cache, so each new session reads its whole
  system prompt again.
- Built on this fork's source (`0673706` and later), not on a Strata release.

## License and credits

Strata is made by **[Niko1221 and the Strata contributors](https://github.com/Niko1221/Strata)** and released under the
**[MIT License](../LICENSE)**. This fork keeps that license and every third-party notice unchanged (the
[notices](../notices) folder, including the Qwen4-35B-A3B model's Apache-2.0 license). The two-card change, this guide and
`tools/docker/unraid-q4-dual.sh` are released under the same MIT License.

The model weights are not part of this repository: Strata downloads them on the first start, under their own licenses.
To support the original project: [GitHub Sponsors](https://github.com/sponsors/Niko1221) or
[Buy Me a Coffee](https://buymeacoffee.com/strataengine).
