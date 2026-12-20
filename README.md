# ColorAI

An iOS app that turns a photo into a colour-by-number puzzle. You pick a photo, the app splits it into numbered regions with a small palette, and you colour it in by tapping.

The puzzle is generated on the phone. There is also an optional FastAPI + OpenCV backend that does the same job on a server, but the app works without it.

## How a puzzle is generated

The on-device pipeline is in [`ColorAI/Engine`](ColorAI/Engine) and written in plain Swift (no OpenCV on iOS):

1. Downscale the photo (768 px on the long side by default)
2. Bilateral smoothing to remove noise but keep edges
3. Convert to CIELAB and run k-means to get the palette (12 colours by default)
4. Morphological cleanup and merging of very small regions
5. Connected-component labelling to find the regions
6. Contour tracing and Douglas-Peucker simplification for the outlines
7. Pole of inaccessibility to place each number where it fits best

There are three presets (`relaxed`, `standard`, `detailed`) that change the colour count and how small a region can be.

## App

- SwiftUI, iOS 17+, SwiftData for saving progress
- Photo picker, tap-to-fill canvas, per-colour progress
- Subscriptions through RevenueCat
- Unit tests for hit-testing, colour parsing and puzzle serialisation (`ColorAITests/`)

## Backend (optional)

[`backend/main.py`](backend/main.py) exposes `POST /generate-puzzle` and returns the same puzzle format as the on-device engine.

```bash
cd backend
docker build -t colorai-backend .
docker run -p 8000:8000 colorai-backend
```

Without Docker, use Python 3.11. The pinned numpy and scikit-learn versions do not install on newer Python versions.

```bash
cd backend
python3.11 -m venv .venv
.venv/bin/pip install -r requirements.txt
.venv/bin/uvicorn main:app --port 8000
```

Debug builds of the app send photos to the backend when the `COLORAI_BACKEND_URL` environment variable is set, for example `http://localhost:8000` (in Xcode: Edit Scheme → Run → Environment Variables). Without it, puzzles are generated on the device.

## Building

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
open ColorAI.xcodeproj
```

GitHub Actions builds the app and runs the tests on every push to `main`. A second, manually triggered workflow uploads signed builds to TestFlight; the setup is described in [`docs/testflight-setup.md`](docs/testflight-setup.md).

## Project structure

```
ColorAI/
  App/          entry point, Info.plist
  Engine/       image processing pipeline
  Models/       puzzle and saved-artwork models
  Services/     generation, backend client, purchases, haptics
  ViewModels/
  Views/
ColorAITests/
backend/        FastAPI + OpenCV service
```
