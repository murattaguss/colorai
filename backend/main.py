"""ColorAI puzzle generation backend.

Optional, paid-compute counterpart to the on-device Swift pipeline in
ColorAI/Engine/ImageQuantizationEngine.swift. The iOS app only calls this service when
PuzzleGenerationMode.cloud is selected, and PuzzleGenerationService always checks the
user's entitlement before doing that — this process should never receive a request from
a non-paying user.

Pipeline: bilateral smoothing -> LAB color quantization via k-means -> morphological
opening -> connected-component region extraction -> contour + approxPolyDP polygon
simplification -> distance-transform pole-of-inaccessibility label placement. Output
schema matches PuzzleDTO/RegionDTO/ColorPaletteDTO in PuzzleModels.swift exactly
(snake_case field names, decoded via explicit CodingKeys on the Swift side).
"""

from typing import List, Tuple

import cv2
import numpy as np
from fastapi import FastAPI, File, Form, HTTPException, UploadFile
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from sklearn.cluster import KMeans

app = FastAPI(title="ColorAI Puzzle Generator", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

MAX_DIMENSION = 900
MIN_REGION_AREA_FRACTION = 0.0004
POLY_APPROX_EPSILON_FRACTION = 0.004
KMEANS_SAMPLE_LIMIT = 20_000


class PointOut(BaseModel):
    x: float
    y: float


class RegionOut(BaseModel):
    id: int
    color_index: int
    polygon: List[PointOut]
    label_position: PointOut
    area: float


class PaletteOut(BaseModel):
    index: int
    hex_code: str


class PuzzleOut(BaseModel):
    width: int
    height: int
    palette: List[PaletteOut]
    regions: List[RegionOut]


def downscale(image: np.ndarray, max_dimension: int) -> np.ndarray:
    height, width = image.shape[:2]
    longer_edge = max(height, width)
    if longer_edge <= max_dimension:
        return image
    scale = max_dimension / float(longer_edge)
    new_size = (max(1, int(width * scale)), max(1, int(height * scale)))
    return cv2.resize(image, new_size, interpolation=cv2.INTER_AREA)


def quantize_colors(lab_image: np.ndarray, color_count: int) -> Tuple[np.ndarray, np.ndarray]:
    """K-means clustering of every pixel's LAB value. Fitting runs on a bounded random
    sample for speed; every pixel is then assigned to its nearest fitted centroid."""
    height, width = lab_image.shape[:2]
    samples = lab_image.reshape(-1, 3).astype(np.float32)

    if samples.shape[0] > KMEANS_SAMPLE_LIMIT:
        rng = np.random.default_rng(seed=42)
        sample_indices = rng.choice(samples.shape[0], size=KMEANS_SAMPLE_LIMIT, replace=False)
        fit_samples = samples[sample_indices]
    else:
        fit_samples = samples

    kmeans = KMeans(n_clusters=color_count, n_init=4, random_state=42)
    kmeans.fit(fit_samples)

    labels = kmeans.predict(samples).reshape(height, width)
    return labels, kmeans.cluster_centers_


def lab_centroid_to_hex(centroid: np.ndarray) -> str:
    """`quantize_colors` fits on LAB values produced by `cv2.cvtColor(uint8, BGR2LAB)`,
    which uses OpenCV's 8-bit convention (L, a, b all scaled to 0-255) — not the "real"
    Lab ranges (L 0-100, a/b roughly -127..127) that `cvtColor` assumes for float32
    input. Converting back through a uint8 array (instead of float32) keeps both legs of
    the round trip on the same convention; mixing them silently reinterprets the same
    numbers on the wrong scale and produces blown-out, wrong-hued colors."""
    lab_pixel = np.clip(centroid, 0, 255).astype(np.uint8).reshape(1, 1, 3)
    bgr_pixel = cv2.cvtColor(lab_pixel, cv2.COLOR_LAB2BGR)[0, 0]
    b, g, r = (int(channel) for channel in bgr_pixel)
    return f"#{r:02X}{g:02X}{b:02X}"


def pole_of_inaccessibility(mask: np.ndarray) -> Tuple[float, float]:
    """Center of the mask's largest inscribed circle, via `cv2.distanceTransform` — the
    point deepest inside the shape, used so a region's number label never lands outside
    the polygon even in narrow concave regions."""
    distance = cv2.distanceTransform(mask, cv2.DIST_L2, 5)
    _, _, _, max_loc = cv2.minMaxLoc(distance)
    return float(max_loc[0]), float(max_loc[1])


def extract_regions(
    label_map: np.ndarray,
    color_count: int,
    min_area: float,
    epsilon_fraction: float,
) -> List[RegionOut]:
    regions: List[RegionOut] = []
    morphology_kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))

    for color_index in range(color_count):
        color_mask = np.where(label_map == color_index, 255, 0).astype(np.uint8)
        if not np.any(color_mask):
            continue

        opened = cv2.morphologyEx(color_mask, cv2.MORPH_OPEN, morphology_kernel)

        num_labels, components = cv2.connectedComponents(opened, connectivity=4)
        for component_id in range(1, num_labels):
            component_mask = np.where(components == component_id, 255, 0).astype(np.uint8)
            area = float(cv2.countNonZero(component_mask))
            if area < min_area:
                continue

            contours, _ = cv2.findContours(component_mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_SIMPLE)
            if not contours:
                continue
            largest_contour = max(contours, key=cv2.contourArea)

            perimeter = cv2.arcLength(largest_contour, True)
            epsilon = max(1.0, epsilon_fraction * perimeter)
            approx = cv2.approxPolyDP(largest_contour, epsilon, True)
            if len(approx) < 3:
                continue

            polygon = [PointOut(x=float(point[0][0]), y=float(point[0][1])) for point in approx]
            polygon.append(polygon[0])

            label_x, label_y = pole_of_inaccessibility(component_mask)

            regions.append(
                RegionOut(
                    id=len(regions),
                    color_index=color_index,
                    polygon=polygon,
                    label_position=PointOut(x=label_x, y=label_y),
                    area=area,
                )
            )

    regions.sort(key=lambda region: region.area)
    for index, region in enumerate(regions):
        region.id = index
    return regions


@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.post("/generate-puzzle", response_model=PuzzleOut)
async def generate_puzzle(image: UploadFile = File(...), color_count: int = Form(12)):
    if color_count < 2 or color_count > 32:
        raise HTTPException(status_code=400, detail="color_count must be between 2 and 32.")

    raw_bytes = await image.read()
    if not raw_bytes:
        raise HTTPException(status_code=400, detail="Uploaded image is empty.")

    file_bytes = np.frombuffer(raw_bytes, dtype=np.uint8)
    bgr_image = cv2.imdecode(file_bytes, cv2.IMREAD_COLOR)
    if bgr_image is None:
        raise HTTPException(status_code=400, detail="Could not decode the uploaded image.")

    bgr_image = downscale(bgr_image, MAX_DIMENSION)
    height, width = bgr_image.shape[:2]

    smoothed = cv2.bilateralFilter(bgr_image, d=9, sigmaColor=50, sigmaSpace=50)
    smoothed = cv2.bilateralFilter(smoothed, d=9, sigmaColor=50, sigmaSpace=50)

    lab_image = cv2.cvtColor(smoothed, cv2.COLOR_BGR2LAB)
    label_map, centroids = quantize_colors(lab_image, color_count)

    total_pixels = width * height
    min_area = max(24.0, total_pixels * MIN_REGION_AREA_FRACTION)

    regions = extract_regions(label_map, color_count, min_area, POLY_APPROX_EPSILON_FRACTION)
    if not regions:
        raise HTTPException(
            status_code=422,
            detail="No paintable regions could be generated from this photo. Try a photo with more distinct color areas.",
        )

    palette = [PaletteOut(index=i, hex_code=lab_centroid_to_hex(centroids[i])) for i in range(color_count)]

    return PuzzleOut(width=width, height=height, palette=palette, regions=regions)
