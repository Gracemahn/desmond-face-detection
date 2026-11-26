# Build from a single folder containing Dockerfile, main.py, requirements.txt, and best.pt:
#   docker build -t desmond-face-api .
# Run locally:
#   docker run -p 7860:7860 desmond-face-api

FROM python:3.11-slim

WORKDIR /app

# Install system libraries required by OpenCV / Ultralytics
RUN apt-get update && apt-get install -y --no-install-recommends \
    libglib2.0-0 \
    libsm6 \
    libxext6 \
    libxrender1 \
    && rm -rf /var/lib/apt/lists/*

# Install Python dependencies
COPY requirements.txt ./requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Copy API code and trained model weights from the same build context
COPY main.py ./main.py
COPY best.pt ./best.pt

# Allow Ultralytics and Matplotlib to write config/cache in /tmp on Hugging Face Spaces
ENV YOLO_CONFIG_DIR=/tmp/Ultralytics
ENV MPLCONFIGDIR=/tmp/matplotlib

# Hugging Face Spaces (Docker SDK) expects port 7860
EXPOSE 7860

CMD ["uvicorn", "main:app", "--host", "0.0.0.0", "--port", "7860"]
