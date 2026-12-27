#!/usr/bin/env python3
"""Minimal, dependency-light QLoRA loop for Windows.

TRL's SFTTrainer hangs during initialisation on this Windows/CUDA stack, so we
run the same Unsloth 4-bit model with a plain PyTorch loop. The dataset is tiny
(a few hundred steps), which makes a manual loop both simpler and faster.
"""
from __future__ import annotations

import argparse
import gc

import torch
import unsloth
from datasets import load_dataset
from torch.utils.data import DataLoader


def parse_args() -> argparse.Namespace:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="unsloth/gemma-3-4b-it")
    ap.add_argument("--data", default="data/identity_sft_expanded.jsonl")
    ap.add_argument("--out", default="checkpoints/fastellm-2.3-lora")
    ap.add_argument("--epochs", type=int, default=3)
    ap.add_argument("--lr", type=float, default=2e-4)
    ap.add_argument("--max-seq", type=int, default=1024)
    ap.add_argument("--r", type=int, default=16)
    ap.add_argument("--merge", action="store_true")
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
    else:
        model, tokenizer = unsloth.FastLanguageModel.from_pretrained(
            model_name=base,
            max_seq_length=max_seq,
            load_in_4bit=True,
            dtype=None,
        )
        model = unsloth.FastLanguageModel.get_peft_model(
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
    model.config.use_cache = False

    dataset = load_dataset("json", data_files=args.data, split="train")
    examples = []
    for row in dataset:
        text = tokenizer.apply_chat_template(
            row["messages"], tokenize=False, add_generation_prompt=False
        )
        encoded = tokenizer(
            text,
            truncation=True,
            max_length=args.max_seq,
            padding=False,
            return_tensors=None,
        )
        if encoded["input_ids"]:
            examples.append(encoded)
    print(f"tokenized {len(examples)} examples", flush=True)

    pad_id = tokenizer.pad_token_id

    def collate(batch: list[dict]) -> dict:
        seqs = [
            torch.tensor(item["input_ids"], dtype=torch.long) for item in batch
        ]
        input_ids = torch.nn.utils.rnn.pad_sequence(
            seqs, batch_first=True, padding_value=pad_id
        )
        attention = torch.nn.utils.rnn.pad_sequence(
            [torch.ones_like(seq) for seq in seqs],
            batch_first=True,
            padding_value=0,
        )
        labels = input_ids.clone()
        labels[attention == 0] = -100
        device = next(model.parameters()).device
        return {
            "input_ids": input_ids.to(device),
            "attention_mask": attention.to(device),
            "labels": labels.to(device),
        }

    loader = DataLoader(
        examples,
        batch_size=1,
        shuffle=True,
        collate_fn=collate,
    )

    trainable = [p for p in model.parameters() if p.requires_grad]
    optimizer = torch.optim.AdamW(trainable, lr=args.lr, weight_decay=0.0)

    model.train()
    for epoch in range(args.epochs):
        total = 0.0
        for step, batch in enumerate(loader, start=1):
            out = model(**batch)
            loss = out.loss
            loss.backward()
            torch.nn.utils.clip_grad_norm_(trainable, 1.0)
            optimizer.step()
            optimizer.zero_grad(set_to_none=True)
            total += float(loss.detach())
            if step % 5 == 0:
                print(
                    f"epoch {epoch + 1}/{args.epochs} "
                    f"step {step}/{len(loader)} loss {float(loss.detach()):.4f}",
                    flush=True,
                )
        print(
            f"epoch {epoch + 1} done, mean loss {total / len(loader):.4f}",
            flush=True,
        )

    model.save_pretrained(args.out)
    tokenizer.save_pretrained(args.out)
    print(f"Saved LoRA adapter to {args.out}", flush=True)

    if args.merge:
        del optimizer, loader
        gc.collect()
        torch.cuda.empty_cache()
        print(f"Merging 16-bit weights to {args.merged_out} ...", flush=True)
        model.save_pretrained_merged(
            args.merged_out, tokenizer, save_method="merged_16bit"
        )
        print("Merge done.", flush=True)


if __name__ == "__main__":
    main()
