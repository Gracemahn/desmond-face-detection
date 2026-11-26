from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps
import streamlit as st
from ultralytics import YOLO

# Locate best.pt: works on Hugging Face Spaces (./best.pt) and locally (../best.pt)
BASE_DIR = Path(__file__).resolve().parent
MODEL_PATH = BASE_DIR / "best.pt"
if not MODEL_PATH.exists():
    MODEL_PATH = BASE_DIR.parent / "best.pt"

# Minimum confidence required to label a detection as "Desmond"
DESMOND_MIN_CONF = 0.65

# RGB colors for bounding boxes
CLASS_COLORS = {
    "Desmond": (0, 180, 0),       # Green
    "other_faces": (0, 110, 255), # Blue
    "Uncertain": (128, 128, 128), # Grey
}
DEFAULT_COLOR = (255, 165, 0)     # Orange fallback

st.set_page_config(
    page_title="Desmond Face Detection",
    page_icon="🔍",
    layout="centered",
)


@st.cache_resource
def load_model() -> YOLO:
    """Load the YOLO11n model once and cache it across reruns."""
    if not MODEL_PATH.exists():
        raise FileNotFoundError(f"Model weights not found at {MODEL_PATH}")
    return YOLO(str(MODEL_PATH))


def draw_detections(image: Image.Image, detections: list[dict]) -> Image.Image:
    """Draw bounding boxes and labels onto a copy of the image (in memory)."""
    annotated = image.copy()
    draw = ImageDraw.Draw(annotated)

    # Scale box thickness and font size with image width for readability on any resolution
    img_width = annotated.size[0]
    line_width = max(2, img_width // 250)
    font_size = max(14, img_width // 40)
    pad = max(4, font_size // 4)

    try:
        font = ImageFont.load_default(size=font_size)
    except TypeError:
        font = ImageFont.load_default()

    for det in detections:
        label = det["label"]
        conf = det["confidence"]
        x1, y1, x2, y2 = det["box"]
        color = CLASS_COLORS.get(label, DEFAULT_COLOR)

        draw.rectangle([x1, y1, x2, y2], outline=color, width=line_width)

        text = f"{label} {conf:.0%}"
        text_bbox = draw.textbbox((x1, y1), text, font=font)
        text_w = text_bbox[2] - text_bbox[0]
        text_h = text_bbox[3] - text_bbox[1]

        # Place label above the box if there is room, otherwise inside the top
        box_h = text_h + pad * 2
        label_y = y1 - box_h if y1 - box_h >= 0 else y1
        draw.rectangle(
            [x1, label_y, x1 + text_w + pad * 2, label_y + box_h],
            fill=color,
        )
        draw.text((x1 + pad, label_y + pad), text, fill=(255, 255, 255), font=font)

    return annotated


def main():
    st.title("Desmond Face Detection")
    st.write(
        "Upload a photo or take one with your camera to detect **Desmond** and **other_faces** "
        "using the trained YOLO11n model (`best.pt`). Images are processed in memory and never saved."
    )

    # Sidebar settings
    st.sidebar.header("Settings")
    conf_threshold = st.sidebar.slider(
        "Confidence Threshold",
        min_value=0.0,
        max_value=1.0,
        value=0.5,
        step=0.05,
        help="Minimum confidence score required to show a detection.",
    )
    st.sidebar.caption(
        "Desmond requires at least 65% confidence; lower-confidence Desmond detections are labeled Uncertain."
    )

    # Input method: upload or camera
    input_mode = st.radio(
        "Choose input method:",
        ["Upload an image", "Take a photo with camera"],
        horizontal=True,
    )

    image_file = None
    if input_mode == "Upload an image":
        image_file = st.file_uploader(
            "Select an image",
            type=["jpg", "jpeg", "png", "webp"],
        )
    else:
        image_file = st.camera_input("Take a photo")

    if image_file is None:
        st.info("Upload an image or take a photo to run face detection.")
        return

    # Open image directly from memory (never write to disk)
    try:
        image = Image.open(image_file)
        image = ImageOps.exif_transpose(image).convert("RGB")
    except Exception:
        st.error("Could not read this file as an image. Please try another JPG or PNG file.")
        return

    # Load model and run inference
    with st.spinner("Running face detection..."):
        model = load_model()
        results = model.predict(source=image, conf=conf_threshold, verbose=False)
        result = results[0]

    detections = []
    if result.boxes is not None:
        for box in result.boxes:
            cls_id = int(box.cls[0])
            label = model.names.get(cls_id, str(cls_id))
            confidence = float(box.conf[0])
            if label == "Desmond" and confidence < DESMOND_MIN_CONF:
                label = "Uncertain"
            x1, y1, x2, y2 = box.xyxy[0].tolist()
            detections.append(
                {
                    "label": label,
                    "confidence": confidence,
                    "box": [x1, y1, x2, y2],
                }
            )

    # Display annotated image
    annotated_image = draw_detections(image, detections)
    st.image(annotated_image, caption="Detection Result", use_container_width=True)

    # Display result list
    st.subheader("Detected Faces")
    if not detections:
        st.warning("No face detected. Try lowering the confidence threshold in the sidebar.")
        return

    for i, det in enumerate(detections, start=1):
        label = det["label"]
        pct = f"{det['confidence']:.1%}"
        if label == "Desmond":
            st.success(f"{i}. **{label}** — {pct} confidence")
        elif label == "other_faces":
            st.info(f"{i}. **{label}** — {pct} confidence")
        elif label == "Uncertain":
            st.markdown(f":gray[{i}. **{label}** — {pct} confidence]")
        else:
            st.write(f"{i}. **{label}** — {pct} confidence")


if __name__ == "__main__":
    main()
