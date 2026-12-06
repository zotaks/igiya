"""
Fine-tune the Meta MMS Pangasinan speech recognizer on iGiya's own recordings (Google Colab).

This is the step the study plans in Chapter 1 ("the researchers will fine-tune [MMS] on Google
Colab"). Only the small Pangasinan ADAPTER (about 2 MB of the 1 B parameters) is trained, so a
free Colab T4 GPU and a few hundred recordings are enough (Pratap et al., 2024).

DATA (collect only with signed consent, see Chapter 1 - Data Privacy Act):
    recordings/
        metadata.csv        file,text,split           (split = train or test)
        aso_t01_001.wav     one word per file, 16 kHz mono WAV (the app's Voice check format)
        ...
  * Record each of the 35 study words (or more) several times, by several speakers:
    teachers, native-speaker reviewers, and consenting learners of the target age.
  * text = the word as spelled in iGiya (aso, andëkët ...). Keep ~20 % as split=test,
    from speakers NOT in train, so the test result is honest.

COLAB:
    !pip install -q transformers datasets accelerate soundfile
    from google.colab import drive; drive.mount('/content/drive')
    !python finetune_mms_adapter.py /content/drive/MyDrive/igiya/recordings /content/drive/MyDrive/igiya/igiya-mms-pag

USE THE RESULT on the XAMPP computer: copy the output folder next to app.py, then before
start_ai_service.bat:   set IGIYA_ASR_MODEL=igiya-mms-pag
The script prints word accuracy on the test recordings before and after training (report both).
"""
from __future__ import annotations

import csv
import sys
from dataclasses import dataclass
from pathlib import Path

import numpy as np

BASE = "facebook/mms-1b-all"
LANG = "pag"
SR = 16_000


def load_rows(folder: Path):
    rows = list(csv.DictReader((folder / "metadata.csv").open(encoding="utf-8")))
    for r in rows:
        r["path"] = str(folder / r["file"])
        r["split"] = (r.get("split") or "train").strip().lower()
    return [r for r in rows if r["split"] == "train"], [r for r in rows if r["split"] == "test"]


def read_audio(path: str) -> np.ndarray:
    import soundfile as sf
    audio, sr = sf.read(path, dtype="float32", always_2d=True)
    audio = audio.mean(axis=1)
    if sr != SR:
        from math import gcd
        from scipy.signal import resample_poly
        g = gcd(sr, SR)
        audio = resample_poly(audio, SR // g, sr // g).astype(np.float32)
    return audio


def word_accuracy(model, processor, rows, device) -> float:
    """Share of test recordings whose transcription is exactly the word (letters only)."""
    import torch
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from scoring import plain, sound_key
    model.eval()
    right = 0
    for r in rows:
        inputs = processor(read_audio(r["path"]), sampling_rate=SR, return_tensors="pt").to(device)
        with torch.no_grad():
            ids = model(**inputs).logits.argmax(-1)[0]
        heard = processor.decode(ids)
        right += sound_key(plain(heard)).replace(" ", "") == sound_key(plain(r["text"])).replace(" ", "")
    return right / max(1, len(rows))


@dataclass
class Collator:
    processor: object

    def __call__(self, features):
        inputs = [{"input_values": f["input_values"]} for f in features]
        labels = [{"input_ids": f["labels"]} for f in features]
        batch = self.processor.pad(inputs, padding=True, return_tensors="pt")
        lab = self.processor.pad(labels=labels, padding=True, return_tensors="pt")
        batch["labels"] = lab["input_ids"].masked_fill(lab.attention_mask.ne(1), -100)
        return batch


def main(data_dir: str, out_dir: str, epochs: int = 8):
    import torch
    from datasets import Dataset
    from transformers import AutoProcessor, Trainer, TrainingArguments, Wav2Vec2ForCTC
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from scoring import fit_to_letters, plain

    train_rows, test_rows = load_rows(Path(data_dir))
    print(f"{len(train_rows)} training and {len(test_rows)} test recordings")
    device = "cuda" if torch.cuda.is_available() else "cpu"

    processor = AutoProcessor.from_pretrained(BASE, target_lang=LANG)
    processor.tokenizer.set_target_lang(LANG)
    model = Wav2Vec2ForCTC.from_pretrained(BASE, target_lang=LANG, ignore_mismatched_sizes=True)
    model.load_adapter(LANG)                     # start from Meta's Pangasinan adapter, not from zero
    model.to(device)
    if test_rows:
        print(f"Word accuracy BEFORE fine-tuning: {word_accuracy(model, processor, test_rows, device):.1%}")

    letters = {k for k in processor.tokenizer.get_vocab() if len(k) == 1 and k.isalpha()}

    def prepare(r):
        audio = read_audio(r["path"])
        text = fit_to_letters(plain(r["text"]), letters)   # letters the model knows (ë -> e, c -> k …)
        return {"input_values": processor(audio, sampling_rate=SR).input_values[0],
                "labels": processor(text=text).input_ids}

    train = Dataset.from_list([prepare(r) for r in train_rows])

    model.freeze_base_model()                    # train only the adapter
    for p in model._get_adapters().values():
        p.requires_grad = True
    model.gradient_checkpointing_enable()

    args = TrainingArguments(
        output_dir=str(Path(out_dir) / "checkpoints"),
        per_device_train_batch_size=8,
        gradient_accumulation_steps=2,
        learning_rate=1e-3,
        num_train_epochs=epochs,
        warmup_steps=20,
        logging_steps=10,
        save_strategy="no",
        fp16=device == "cuda",
        report_to=[],
        remove_unused_columns=False,
    )
    Trainer(model=model, args=args, train_dataset=train, data_collator=Collator(processor)).train()

    if test_rows:
        print(f"Word accuracy AFTER fine-tuning:  {word_accuracy(model, processor, test_rows, device):.1%}")
    model.save_pretrained(out_dir)
    processor.save_pretrained(out_dir)
    print(f"Saved to {out_dir}. On the XAMPP computer: set IGIYA_ASR_MODEL={Path(out_dir).name}")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 8)
