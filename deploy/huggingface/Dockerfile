# Obraz pro Hugging Face Spaces (Docker). Skládá ho deploy.sh, ručně se nespouští.
FROM python:3.11-slim-bookworm

# OpenCV (součást YOLO) potřebuje tyto systémové knihovny
RUN apt-get update && apt-get install -y --no-install-recommends libgl1 libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

# Hugging Face spouští kontejner jako uživatel 1000
RUN useradd -m -u 1000 user
USER user
ENV HOME=/home/user \
    PATH=/home/user/.local/bin:$PATH \
    YOLO_CONFIG_DIR=/tmp/Ultralytics \
    PYTHONUNBUFFERED=1
WORKDIR /home/user/code

# PyTorch jen pro procesor (bez grafické karty) – je mnohem menší
COPY --chown=user server/requirements.txt server/requirements.txt
RUN pip install --no-cache-dir --user torch torchvision --index-url https://download.pytorch.org/whl/cpu \
 && pip install --no-cache-dir --user -r server/requirements.txt

COPY --chown=user server server
WORKDIR /home/user/code/server
# AI model stáhnout už při sestavení, ať první návštěvník nečeká
RUN python -c "from ultralytics import YOLO; YOLO('yolo11n.pt')"

EXPOSE 7860
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "7860"]
