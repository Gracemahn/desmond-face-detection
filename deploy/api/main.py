from contextlib import asynccontextmanager
import io
from pathlib import Path
from typing import Optional

from fastapi import FastAPI, File, Form, HTTPException, Request, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from PIL import Image, ImageOps, UnidentifiedImageError
from ultralytics import YOLO

# Locate best.pt: works both inside Docker (/app/best.pt) and locally (../best.pt)
BASE_DIR = Path(__file__).resolve().parent
MODEL_PATH = BASE_DIR / "best.pt"
if not MODEL_PATH.exists():
    MODEL_PATH = BASE_DIR.parent / "best.pt"

# Global model reference loaded once at startup
model: Optional[YOLO] = None


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Load the YOLO model once when the server starts."""
    global model
    if not MODEL_PATH.exists():
        raise RuntimeError(f"Model weights not found at {MODEL_PATH}")
    model = YOLO(str(MODEL_PATH))
    yield
    model = None


app = FastAPI(
    title="Desmond Face Detection API",
    description="YOLO11n inference API for detecting 'Desmond' and 'other_faces'.",
    version="1.0.0",
    lifespan=lifespan,
)

# Allow requests from any origin (needed for web and mobile clients)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.get("/")
def read_root():
    """Health check endpoint."""
    return {
        "status": "ok",
        "message": "Desmond Face Detection API is running",
        "classes": model.names if model is not None else {},
    }


@app.post("/predict")
async def predict(
    request: Request,
    file: UploadFile = File(...),
    conf: float = Form(0.5),
):
    """Run face detection on an uploaded image and return bounding boxes."""
    if model is None:
        raise HTTPException(status_code=503, detail="Model is not loaded yet.")

    # Also allow passing ?conf=... as a query parameter if provided
    query_conf = request.query_params.get("conf")
    if query_conf is not None:
        try:
            conf = float(query_conf)
        except ValueError:
            raise HTTPException(status_code=400, detail="'conf' must be a valid float.")

    if not 0.0 <= conf <= 1.0:
        raise HTTPException(status_code=400, detail="'conf' must be between 0.0 and 1.0.")

    # Read and validate the uploaded image
    contents = await file.read()
    if not contents:
        raise HTTPException(status_code=400, detail="Uploaded file is empty.")

    try:
        image = Image.open(io.BytesIO(contents))
        # Apply EXIF orientation (fixes rotated phone camera photos) and convert to RGB
        image = ImageOps.exif_transpose(image).convert("RGB")
    except (UnidentifiedImageError, Exception):
        raise HTTPException(
            status_code=400,
            detail="Invalid or corrupted image file. Please upload a valid image (JPG, PNG, etc.).",
        )

    width, height = image.size

    # Run YOLO inference
    results = model.predict(source=image, conf=conf, verbose=False)
    result = results[0]

    # Relabel low-confidence "Desmond" detections (< 0.65) as "Uncertain"
    desmond_min_conf = 0.65

    detections = []
    if result.boxes is not None:
        for box in result.boxes:
            cls_id = int(box.cls[0])
            label = model.names.get(cls_id, str(cls_id))
            raw_conf = float(box.conf[0])
            if label == "Desmond" and raw_conf < desmond_min_conf:
                label = "Uncertain"
            confidence = round(raw_conf, 4)
            x1, y1, x2, y2 = [round(float(coord), 2) for coord in box.xyxy[0].tolist()]
            detections.append(
                {
                    "label": label,
                    "confidence": confidence,
                    "box": [x1, y1, x2, y2],
                }
            )

    return {
        "width": width,
        "height": height,
        "detections": detections,
    }
