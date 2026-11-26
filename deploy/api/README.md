---
title: Desmond Face Detection API
emoji: 🔍
colorFrom: green
colorTo: blue
sdk: docker
app_port: 7860
pinned: false
---

# Desmond Face Detection API

FastAPI inference server for the YOLO11n face detection model (`best.pt`) with two classes: `Desmond` and `other_faces`.

## Endpoints
- `GET /` — Health check and class list
- `POST /predict` — Multipart form upload (`file` + optional `conf` float, default `0.5`) returning image dimensions and detections (`label`, `confidence`, `box`).
