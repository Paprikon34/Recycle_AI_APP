"""
Natrénuje YOLO klasifikátor odpadu a uloží ho jako server/models/waste.pt.

Spuštění (ze složky server/, po prepare_dataset.py):
  .venv/bin/python training/train.py --data training/dataset --epochs 30

Na Macu s Apple Silicon se použije GPU (mps), na PC s NVIDIA kartou cuda, jinak CPU.
Rychlejší alternativa: Google Colab s GPU zdarma (viz training/README.md).
"""

import argparse
import shutil
from pathlib import Path

SERVER_DIR = Path(__file__).resolve().parent.parent


def pick_device() -> str:
    import torch
    if torch.cuda.is_available():
        return "0"
    if torch.backends.mps.is_available():
        return "mps"
    return "cpu"


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default="training/dataset", help="výstup z prepare_dataset.py")
    ap.add_argument("--model", default="yolo11n-cls.pt", help="výchozí model (n = nejmenší, s/m = přesnější)")
    ap.add_argument("--epochs", type=int, default=30)
    ap.add_argument("--imgsz", type=int, default=224)
    ap.add_argument("--batch", type=int, default=32)
    ap.add_argument("--device", default=None, help="cpu / mps / 0 (výchozí: automaticky)")
    ap.add_argument("--out", default=str(SERVER_DIR / "models" / "waste.pt"))
    args = ap.parse_args()

    from ultralytics import YOLO

    data = Path(args.data).resolve()
    if not (data / "train").is_dir() or not (data / "val").is_dir():
        raise SystemExit(f"{data} nemá train/ a val/ – nejdřív spusť prepare_dataset.py")

    model = YOLO(args.model)  # předtrénovaný na ImageNet, my ho jen „doučíme“ na odpad
    model.train(
        data=str(data),
        epochs=args.epochs,
        imgsz=args.imgsz,
        batch=args.batch,
        device=args.device or pick_device(),
        project=str(SERVER_DIR / "training" / "runs"),
        name="waste",
        exist_ok=True,
    )

    best = Path(model.trainer.best)
    Path(args.out).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(best, args.out)
    metrics = YOLO(args.out).val(
        data=str(data), imgsz=args.imgsz, verbose=False, plots=False,
        project=str(SERVER_DIR / "training" / "runs"), name="waste_val", exist_ok=True,
    )
    print(f"\nPřesnost na ověřovacích fotkách: top1 {metrics.top1:.1%}, top5 {metrics.top5:.1%}")
    print(f"Model uložen: {args.out}")
    print("Spusť server s ním:  MODEL_PATH=models/waste.pt .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000")


if __name__ == "__main__":
    main()
