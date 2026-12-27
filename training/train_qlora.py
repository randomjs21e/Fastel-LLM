#!/usr/bin/env python3
"""QLoRA fine-tune that gives an open Gemma base the FastLLM 2.3 identity.

Run through ``run_train.bat`` (it sets HF_HOME and the D: cache paths):

    run_train.bat
    run_train.bat --base unsloth/gemma-3-1b-it --out checkpoints/fastellm-2.3-1b

The default is Gemma 3 4B, the model the app ships as its flagship.
"""
from __future__ import annotations

import argparse

import unsloth
from datasets import load_dataset
from trl import SFTConfig, SFTTrainer


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="unsloth/gemma-3-4b-it")
    ap.add_argument("--data", default="data/identity_sft_expanded.jsonl")
    ap.add_argument("--out", default="checkpoints/fastellm-2.3-lora")
    ap.add_argument("--epochs", type=float, default=3.0)
    ap.add_argument("--lr", type=float, default=2e-4)
    ap.add_argument("--max-seq", type=int, default=1024)
    ap.add_argument("--r", type=int, default=16)
    ap.add_argument("--merge", action="store_true",
                    help="also export a merged 16-bit checkpoint for GGUF")
    ap.add_argument("--merged-out", default="dist/merged")
    return ap.parse_args()


def load_model(base: str, max_seq: int, r: int):
    target_modules = [
        "q_proj", "k_proj", "v_proj", "o_proj",
        "gate_proj", "up_proj", "down_proj",
    ]

    fast_model = getattr(unsloth, "FastModel", None)
    if fast_model is not None:
        model, tokenizer = fast_model.from_pretrained(
            model_name=base,
            max_seq_length=max_seq,
            load_in_4bit=True,
            dtype=None,
        )
        model = fast_model.get_peft_model(
            model,
            r=r,
            lora_alpha=r * 2,
            lora_dropout=0.0,
            bias="none",
            target_modules=target_modules,
            use_gradient_checkpointing=True,
            random_state=3407,
            finetune_vision_layers=False,
            finetune_language_layers=True,
            finetune_attention_modules=True,
            finetune_mlp_modules=True,
        )
        return model, tokenizer

    fast_lm = unsloth.FastLanguageModel
    model, tokenizer = fast_lm.from_pretrained(
        model_name=base,
        max_seq_length=max_seq,
        load_in_4bit=True,
        dtype=None,
    )
    model = fast_lm.get_peft_model(
        model,
        r=r,
        lora_alpha=r * 2,
        lora_dropout=0.0,
        bias="none",
        target_modules=target_modules,
        use_gradient_checkpointing=True,
        random_state=3407,
    )
    return model, tokenizer


def main() -> None:
    args = parse_args()
    model, tokenizer = load_model(args.base, args.max_seq, args.r)

    if tokenizer.pad_token is None:
        tokenizer.pad_token = tokenizer.eos_token
    tokenizer.padding_side = "right"

    dataset = load_dataset("json", data_files=args.data, split="train")

    def render(row: dict) -> dict:
        return {
            "text": tokenizer.apply_chat_template(
                row["messages"], tokenize=False, add_generation_prompt=False
            )
        }

    dataset = dataset.map(render, remove_columns=dataset.column_names)

    trainer = SFTTrainer(
        model=model,
        processing_class=tokenizer,
        train_dataset=dataset,
        args=SFTConfig(
            output_dir=args.out,
            per_device_train_batch_size=1,
            gradient_accumulation_steps=8,
            num_train_epochs=args.epochs,
            learning_rate=args.lr,
            logging_steps=1,
            save_steps=20,
            save_total_limit=2,
            optim="adamw_8bit",
            lr_scheduler_type="cosine",
            warmup_steps=2,
            max_length=args.max_seq,
            dataset_text_field="text",
            bf16=True,
            fp16=False,
            report_to="none",
        ),
    )
    trainer.train()

    model.save_pretrained(args.out)
    tokenizer.save_pretrained(args.out)
    print(f"Saved LoRA adapter to {args.out}")

    if args.merge:
        import gc

        import torch

        del trainer
        gc.collect()
        torch.cuda.empty_cache()
        print(f"Merging 16-bit weights to {args.merged_out} ...")
        model.save_pretrained_merged(
            args.merged_out, tokenizer, save_method="merged_16bit"
        )
        print("Merge done.")


if __name__ == "__main__":
    main()
