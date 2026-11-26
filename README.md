# Desmond Face Detection (YOLO11n)

A face detection project built for **Assignment 3: Ultralytics Object Detection**. It uses a custom-trained **YOLO11n** model (`best.pt`) that distinguishes **Desmond** from **other_faces**, served through a FastAPI backend, a Streamlit web app, and a Flutter Android mobile app.

## 🔗 Live Demo

**Web app:** https://desmond-face-detector.streamlit.app/

> The app is hosted on Streamlit's free tier, so it may take 30–60 seconds to wake up after a period of inactivity.

---

## Model & Training Summary

- **Platform:** Ultralytics Platform
- **Architecture:** YOLO11n
- **Dataset:** 312 images, 2 classes (`Desmond`, `other_faces`)
- **Validation Metrics:**
  - **mAP50:** 89.0%
  - **Precision:** 82.3%
  - **Recall:** 82.1%

---

## Project Structure

```text
desmond-face-detection/
  best.pt               # Trained YOLO11n weights
  api/                  # FastAPI inference server (development)
  webapp/               # Streamlit web app (development)
  mobile/               # Flutter Android app
  deploy/
    api/                # Self-contained folder for Hugging Face Spaces (Docker SDK)
    webapp/             # Self-contained folder for Hugging Face Spaces (Streamlit SDK)
  .gitignore
  README.md
```

---

## Running Locally

### 1. Inference API (`api/`)

```bash
cd api
pip install -r requirements.txt
uvicorn main:app --host 0.0.0.0 --port 8000
```

- `GET /` — returns server status and model classes.
- `POST /predict` — accepts multipart `file` and optional `conf` (default `0.5`). Any `Desmond` detection with confidence below `0.65` is relabeled as `Uncertain`. Returns:
  ```json
  {
    "width": 640,
    "height": 480,
    "detections": [
      {
        "label": "Desmond",
        "confidence": 0.92,
        "box": [120.5, 80.2, 310.0, 290.4]
      }
    ]
  }
  ```

### 2. Streamlit Web App (`webapp/`)

```bash
cd webapp
pip install -r requirements.txt
streamlit run app.py
```

- Upload an image or take a photo with your camera (processed in memory, never saved to disk).
- Adjust the confidence threshold in the sidebar (default `0.5`; `Desmond` requires at least `65%` confidence, otherwise it is labeled `Uncertain`).
- Bounding boxes are colour-coded: **green** for `Desmond`, **blue** for `other_faces`, and **grey** for `Uncertain`.

### 3. Flutter Mobile App (`mobile/`)

1. Start the API (`uvicorn main:app --host 0.0.0.0 --port 8000`).
2. Set `apiBaseUrl` at the top of `mobile/lib/main.dart`:
   - **Android Emulator:** `http://10.0.2.2:8000`
   - **Real Phone (same Wi-Fi):** `http://<YOUR_PC_IP>:8000` (find your IP with `ipconfig` on Windows)
3. Run the app:
   ```bash
   cd mobile
   flutter pub get
   flutter run
   ```

---

## Deploying to Hugging Face Spaces

Ready-to-upload folders are prepared in `deploy/`:

### Deploy the API (Docker SDK)

1. Create a new Space on Hugging Face and choose **Docker** as the SDK.
2. Upload all files inside `deploy/api/` (`Dockerfile`, `main.py`, `requirements.txt`, `best.pt`, `README.md`) to the Space root.
3. The Space builds the Docker image and runs Uvicorn on port `7860`.
4. Your live API URL will look like: `https://<your-username>-<space-name>.hf.space`.

### Deploy the Web App (Streamlit SDK)

1. Create a new Space on Hugging Face and choose **Streamlit** as the SDK.
2. Upload all files inside `deploy/webapp/` (`app.py`, `requirements.txt`, `best.pt`, `README.md`) to the Space root.
3. Hugging Face Spaces will automatically launch `app.py`.

### Rebuild the Android APK for the Live API

1. Open `mobile/lib/main.dart` and update `apiBaseUrl` at the top of the file to your Hugging Face Space URL:
   ```dart
   const String apiBaseUrl = 'https://<your-username>-<space-name>.hf.space';
   ```
2. Build the release APK:
   ```bash
   cd mobile
   flutter build apk --release
   ```
3. The APK will be generated at `mobile/build/app/outputs/flutter-apk/app-release.apk`.

---

## Limitations

- **Small dataset:** Trained on 312 images, which limits generalization to unseen environments.
- **Limited face variety:** The `other_faces` class was trained on a limited variety of other people's faces.
- **Lighting and group sensitivity:** Detection confidence can drop in low light, coloured lighting, or crowded group photos.
