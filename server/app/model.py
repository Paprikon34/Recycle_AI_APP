"""
Obal kolem AI modelu.

Zbytek serveru volá jen WasteModel.predict(bytes) -> [(label, confidence), ...].
Díky tomu můžeme model kdykoliv vyměnit (jiný hotový model, vlastní dotrénovaný…)
a appka ani API se nemusí měnit.

TODO: nahradit ukázkovou (DEMO) logiku skutečným modelem, např.:
  - hotový klasifikátor obrázků dotrénovaný na odpad (PyTorch / ONNX / TensorFlow)
  - soubor modelu dát do server/models/ (do gitu se nenahrává, je velký)
Labely, které model vrací, musí odpovídat klíčům ve waste_guide.py.
"""

import hashlib
from typing import List, Tuple

from .waste_guide import WASTE_GUIDE


class WasteModel:
    name = "demo (bez skutečného AI)"

    def __init__(self) -> None:
        # Tady se později načte model, např.:
        # self.session = onnxruntime.InferenceSession("models/waste.onnx")
        self.labels = list(WASTE_GUIDE.keys())

    def predict(self, image_bytes: bytes) -> List[Tuple[str, float]]:
        # DEMO: podle obsahu fotky vybere „náhodnou“ (ale pro stejnou fotku vždy stejnou)
        # kategorii, aby šla appka vyzkoušet celá i bez modelu.
        h = int(hashlib.sha256(image_bytes).hexdigest(), 16)
        n = len(self.labels)
        picks = [self.labels[(h >> (i * 8)) % n] for i in range(8)]
        unique = list(dict.fromkeys(picks))[:4]
        confidences = [0.72, 0.15, 0.08, 0.05]
        return list(zip(unique, confidences))
