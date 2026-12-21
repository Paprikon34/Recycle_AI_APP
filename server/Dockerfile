FROM python:3.12-slim-bookworm

# OpenCV (vyžadováno Ultralytics/YOLO) potřebuje tyto knihovny
RUN apt-get update && apt-get install -y --no-install-recommends \
    libgl1 \
    libglib2.0-0 \
    && rm -rf /var/lib/apt/lists/*

RUN useradd -m -u 1000 appuser

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    YOLO_CONFIG_DIR=/tmp/Ultralytics \
    HF_HOME=/code/server/storage/hf_cache \
    HOME=/home/appuser \
    PATH=/home/appuser/.local/bin:$PATH

WORKDIR /code/server

COPY requirements.txt /code/server/requirements.txt

# PyTorch CPU-only (server nemá GPU, šetří několik GB)
RUN pip install --no-cache-dir torch torchvision --index-url https://download.pytorch.org/whl/cpu \
    && pip install --no-cache-dir -r /code/server/requirements.txt

COPY --chown=appuser:appuser app /code/server/app
COPY --chown=appuser:appuser data /code/server/data
COPY --chown=appuser:appuser models /code/server/models
COPY --chown=appuser:appuser web /code/server/web

RUN mkdir -p /code/server/storage && chown -R appuser:appuser /code/server/storage

USER appuser

EXPOSE 8000

CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000", "--proxy-headers", "--forwarded-allow-ips=*"]
